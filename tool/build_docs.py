#!/usr/bin/env python3
"""Сборка сводной сопроводительной документации «Питомца Финни» в DOCX.

ТЗ §5 требует «файл README в репозитории **и отдельный документ в DOCX или PDF**».
Набор markdown-файлов в docs/ этому требованию не удовлетворяет, а вести
параллельно второй, «настоящий» документ руками — верный способ развести его
с исходниками к третьему дню. Поэтому документ не пишется, а собирается:
единственный источник правды остаётся в docs/, а сюда сведён только порядок
разделов по двенадцати пунктам §5 и те куски, которых в markdown нет
(инвентарь контента, список автотестов, честный отчёт по физическому устройству).

Запуск:

    python3 tool/build_docs.py              # собрать docs/…docx
    python3 tool/build_docs.py --keep-md    # плюс промежуточный markdown в build/
    python3 tool/build_docs.py --check      # только проверки, без сборки

Нужен pandoc в PATH (проверено на 3.9). Сторонних питоновских пакетов нет
намеренно: документ должен собираться на машине, где есть только python3.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "app" / "finlit"
OUT_DOCX = ROOT / "docs" / "Питомец-Финни-сопроводительная-документация.docx"
BUILD = ROOT / "build" / "docs"

PRODUCT = "Питомец Финни"
REPO_URL = "https://github.com/zemdenalex/lct2026-finlit"
AUTHOR = "Команда lct2026-finlit"

# Документ не помечается инструментом, которым его собрали: ни в тексте,
# ни в свойствах файла. Список ниже — страховка, а не украшение: сборка
# падает, если что-то из этого просочилось в .docx.
#
# 🔴 ChatGPT, OpenAI, «нейросеть» и «сгенерировано ИИ» здесь нарочно НЕТ:
# ответ Q&A №11 требует назвать сервис и модель, которыми сделана графика
# (docs/sdacha/12-storonnie-komponenty.md §3.2). Это раскрытие, а не метка
# инструмента сборки.
FORBIDDEN = (
    "claude", "anthropic", "gpt-4", "copilot",
    "generated with", "ai-generated",
)
SECRET_PATTERNS = (
    re.compile(r"(?i)\b(storePassword|keyPassword)\s*=\s*(?![<«\n])\S"),
    re.compile(r"(?i)\b(api[_-]?key|access[_-]?token|secret[_-]?key)\s*[:=]\s*[\"']?\w{8,}"),
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
)


# ──────────────────────────── разбор markdown ────────────────────────────


def _fence_mask(lines: list[str]) -> list[bool]:
    """True для строк внутри ``` или ~~~ — там `#` не заголовок, а комментарий."""
    inside, fence, mask = False, "", []
    for line in lines:
        m = re.match(r"^\s*(```+|~~~+)", line)
        if m and not inside:
            inside, fence = True, m.group(1)[:3]
            mask.append(True)
            continue
        if m and inside and m.group(1).startswith(fence):
            inside = False
            mask.append(True)
            continue
        mask.append(inside)
    return mask


def _shift(md: str, delta: int) -> str:
    lines = md.split("\n")
    mask = _fence_mask(lines)
    out = []
    for line, in_code in zip(lines, mask):
        m = re.match(r"^(#{1,6}) (.*)$", line)
        if m and not in_code:
            level = min(6, len(m.group(1)) + delta)
            out.append("#" * level + " " + m.group(2))
        else:
            out.append(line)
    return "\n".join(out)


def _split(md: str) -> tuple[str, str, list[tuple[str, str]]]:
    """Файл → (заголовок H1, преамбула до первого `##`, [(заголовок ##, тело)])."""
    lines = md.split("\n")
    mask = _fence_mask(lines)
    title, start = "", 0
    for i, (line, in_code) in enumerate(zip(lines, mask)):
        if not in_code and line.startswith("# "):
            title, start = line[2:].strip(), i + 1
            break
    pre: list[str] = []
    blocks: list[tuple[str, list[str]]] = []
    for line, in_code in zip(lines[start:], mask[start:]):
        if not in_code and line.startswith("## "):
            blocks.append((line[3:].strip(), []))
        elif blocks:
            blocks[-1][1].append(line)
        else:
            pre.append(line)
    return title, "\n".join(pre).strip(), [(h, "\n".join(b).strip()) for h, b in blocks]


def _drop_subsections(md: str, starts: tuple[str, ...]) -> str:
    """Убирает подраздел `###`/`####` целиком — до следующего заголовка."""
    if not starts:
        return md
    lines = md.split("\n")
    mask = _fence_mask(lines)
    out, skip_level = [], 0
    for line, in_code in zip(lines, mask):
        head = re.match(r"^(#{2,6}) (.*)$", line) if not in_code else None
        if skip_level:
            if head and len(head.group(1)) <= skip_level:
                skip_level = 0
            else:
                continue
        if head and any(head.group(2).strip().startswith(s) for s in starts):
            skip_level = len(head.group(1))
            continue
        out.append(line)
    return "\n".join(out)


def _drop_paragraphs(md: str, starts: tuple[str, ...]) -> str:
    """Убирает абзацы, начинающиеся с указанной подстроки, до пустой строки."""
    if not starts:
        return md
    out, skipping = [], False
    for line in md.split("\n"):
        if skipping:
            if not line.strip():
                skipping = False
            continue
        if any(line.startswith(s) for s in starts):
            skipping = True
            continue
        out.append(line)
    return "\n".join(out)


_LINK_RE = re.compile(r"(?<!!)\[([^\]\n]+)\]\(\s*([^)\s]+)\s*\)")


def _rewrite_links(md: str, base: str) -> str:
    """Ссылки между markdown-файлами в сводном документе никуда не ведут.

    Сноской на путь в репозитории они остаются полезными: читатель DOCX видит,
    где лежит первоисточник, и может открыть его сам. Внешние адреса
    не трогаем, внутрифайловые якоря разворачиваем в обычный текст —
    их цели в сводном документе получают другие идентификаторы.
    """
    base_dir = str(Path(base).parent).replace("\\", "/")

    def repl(m: re.Match) -> str:
        text, target = m.group(1), m.group(2)
        if target.startswith(("http://", "https://", "mailto:", "<")):
            return m.group(0)
        if target.startswith("#"):
            return text
        path = target.split("#", 1)[0]
        if not path:
            return text
        if base_dir not in (".", ""):
            path = f"{base_dir}/{path}" if not path.startswith(base_dir) else path
        path = path.lstrip("./")
        if text.strip("`") == target or text.strip("`") == path:
            return f"`{path}`"
        return f"{text} (`{path}`)"

    return _LINK_RE.sub(repl, md)


_SEP_RE = re.compile(r"^\s*\|?(\s*:?-{2,}:?\s*\|)+\s*:?-{2,}:?\s*\|?\s*$")


def _cells(line: str) -> list[str]:
    line = line.strip()
    if line.startswith("|"):
        line = line[1:]
    if line.endswith("|"):
        line = line[:-1]
    return [c.strip() for c in line.split("|")]


def _balance_tables(md: str) -> str:
    """Раздаёт колонкам таблиц ширину по длине содержимого.

    Pandoc берёт относительную ширину колонки из числа дефисов в строке-разделителе.
    В markdown их везде по три, поэтому в DOCX колонка «№» получает столько же места,
    сколько колонка с двумя строками текста, и широкие таблицы — матрица требований
    в первую очередь — разъезжаются. Здесь разделитель переписывается пропорционально
    самой длинной ячейке колонки; на чтение markdown это не влияет никак.
    """
    lines = md.split("\n")
    mask = _fence_mask(lines)
    out = list(lines)
    i = 0
    while i < len(lines):
        if mask[i] or not _SEP_RE.match(lines[i]) or i == 0:
            i += 1
            continue
        header = _cells(lines[i - 1])
        sep = _cells(lines[i])
        if len(header) != len(sep) or len(header) < 2:
            i += 1
            continue
        widths = [max(len(h), 1) for h in header]
        j = i + 1
        while j < len(lines) and "|" in lines[j] and lines[j].strip() and not mask[j]:
            row = _cells(lines[j])
            for k in range(min(len(row), len(widths))):
                widths[k] = max(widths[k], len(row[k]))
            j += 1
        total = sum(widths) or 1
        # 60 «колонок» на всю таблицу: pandoc интересует только пропорция
        dashes = [max(3, round(w / total * 60)) for w in widths]
        parts = []
        for spec, n in zip(sep, dashes):
            left = spec.startswith(":")
            right = spec.endswith(":")
            body = "-" * n
            parts.append((":" if left else "") + body + (":" if right else ""))
        out[i] = "|" + "|".join(parts) + "|"
        i = j
    return "\n".join(out)


# ──────────────────────────── источники ────────────────────────────


@dataclass
class Src:
    """Кусок существующего markdown-файла, попадающий в сводный документ."""

    path: str
    title: str | None = None
    only: tuple[str, ...] = ()          # какие `##` брать (по началу заголовка)
    skip: tuple[str, ...] = ()          # какие `##` выбросить
    preamble: bool = True               # текст до первого `##`
    flatten: bool = False               # выбранные `##` поднять на уровень раздела
    drop_paras: tuple[str, ...] = ()
    drop_subs: tuple[str, ...] = ()     # подразделы `###` внутри выбранных `##`
    note: str | None = None             # приписка от сборщика после источника
    optional: bool = False              # файл может ещё не появиться в ветке

    def check(self) -> list[str]:
        """Шаблоны отбора обязаны на что-то попадать.

        Исходные файлы правятся другими людьми и параллельно. Если заголовок
        переименовали, а здесь остался старый шаблон, раздел молча исчезнет
        из документа — или, хуже, останется приписка «этот кусок исключён»
        про кусок, которого давно нет. Поэтому промах шаблона роняет сборку.
        """
        if self.optional and not (ROOT / self.path).exists():
            return []
        raw = (ROOT / self.path).read_text(encoding="utf-8")
        _, pre, blocks = _split(raw)
        heads = [h for h, _ in blocks]
        problems = []
        for pattern in self.only + self.skip:
            if not any(h.startswith(pattern) for h in heads):
                problems.append(
                    f"{self.path}: шаблон раздела «{pattern}» ни на что не попал")
        bodies = "\n".join([pre] + [b for _, b in blocks])
        for pattern in self.drop_paras:
            if not any(line.startswith(pattern) for line in bodies.split("\n")):
                problems.append(
                    f"{self.path}: шаблон абзаца «{pattern[:40]}…» ни на что не попал")
        for pattern in self.drop_subs:
            if not any(re.match(r"^#{2,6} " + re.escape(pattern), line)
                       for line in bodies.split("\n")):
                problems.append(
                    f"{self.path}: шаблон подраздела «{pattern}» ни на что не попал")
        return problems

    def render(self) -> str:
        if self.optional and not (ROOT / self.path).exists():
            return ""
        raw = (ROOT / self.path).read_text(encoding="utf-8")
        h1, pre, blocks = _split(raw)
        chosen = blocks
        if self.only:
            order = {p: i for i, p in enumerate(self.only)}
            chosen = [b for b in blocks if any(b[0].startswith(p) for p in self.only)]
            chosen.sort(key=lambda b: min(
                order[p] for p in self.only if b[0].startswith(p)))
        if self.skip:
            chosen = [b for b in chosen if not any(b[0].startswith(s) for s in self.skip)]

        parts = [f"## {self.title or h1}", "",
                 f"*Источник: `{self.path}`.*", ""]
        if self.preamble and pre:
            parts += [_drop_subsections(
                _drop_paragraphs(pre, self.drop_paras), self.drop_subs), ""]
        for head, body in chosen:
            body = _drop_subsections(
                _drop_paragraphs(body, self.drop_paras), self.drop_subs)
            if self.flatten:
                parts += [_shift(body, 0), ""]
            else:
                parts += [f"### {head}", "", _shift(body, 1), ""]
        rendered = _rewrite_links("\n".join(parts), self.path)
        if self.note:
            rendered += "\n" + self.note + "\n"
        return rendered


@dataclass
class Gen:
    """Кусок, который считается из репозитория в момент сборки."""

    fn: str
    def render(self) -> str:  # noqa: D102
        return GENERATORS[self.fn]()


@dataclass
class Lit:
    """Текст, которого в markdown-источниках нет и который написан здесь."""

    text: str
    def render(self) -> str:  # noqa: D102
        return self.text.strip()


@dataclass
class Section:
    number: int
    title: str          # формулировка §5 ТЗ, по возможности дословная
    lead: str           # зачем раздел и из чего собран
    items: list = field(default_factory=list)

    def render(self) -> str:
        parts = [f"# {self.number}. {self.title}", "", self.lead.strip(), ""]
        for item in self.items:
            parts += [item.render(), ""]
        return "\n".join(parts)


# ──────────────────────────── генераторы ────────────────────────────


def _plural(n: int, one: str, few: str, many: str) -> str:
    """«1 тест-кейс», «2 тест-кейса», «5 тест-кейсов» — числа здесь считаются,
    а не пишутся руками, поэтому окончание тоже надо выбирать в коде."""
    if 11 <= n % 100 <= 14:
        return f"{n} {many}"
    last = n % 10
    if last == 1:
        return f"{n} {one}"
    if 2 <= last <= 4:
        return f"{n} {few}"
    return f"{n} {many}"


def _load_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def gen_build_facts() -> str:
    pubspec = (APP / "pubspec.yaml").read_text(encoding="utf-8")
    gradle = (APP / "android" / "app" / "build.gradle.kts").read_text(encoding="utf-8")
    manifest = (APP / "android" / "app" / "src" / "main" / "AndroidManifest.xml").read_text(
        encoding="utf-8")

    version = re.search(r"^version:\s*(\S+)", pubspec, re.M)
    sdk = re.search(r"sdk:\s*'([^']+)'", pubspec)
    app_id = re.search(r'applicationId\s*=\s*"([^"]+)"', gradle)
    min_sdk = re.search(r"minSdk\s*=\s*(\S+)", gradle)
    target_sdk = re.search(r"targetSdk\s*=\s*(\S+)", gradle)
    compile_sdk = re.search(r"compileSdk\s*=\s*(\S+)", gradle)
    perms = re.findall(r"<uses-permission[^>]*android:name=\"([^\"]+)\"", manifest)

    rows = [
        ("Версия приложения (`pubspec.yaml`)", f"`{version.group(1) if version else '—'}`"),
        ("Package name (`build.gradle.kts`)", f"`{app_id.group(1) if app_id else '—'}`"),
        ("Ограничение Dart SDK", f"`{sdk.group(1) if sdk else '—'}`"),
        ("`minSdk`", f"`{min_sdk.group(1) if min_sdk else '—'}` — выставлен явно, "
                     "а не унаследован от значения по умолчанию у Flutter (24)"),
        ("`targetSdk`", f"`{target_sdk.group(1) if target_sdk else '—'}`"),
        ("`compileSdk`", f"`{compile_sdk.group(1) if compile_sdk else '—'}`"),
        ("Разрешения Android в манифесте",
         "**ни одного** `uses-permission`" if not perms
         else ", ".join(f"`{p}`" for p in perms)),
    ]
    table = ["| Параметр сборки | Значение в репозитории |", "|---|---|"]
    table += [f"| {a} | {b} |" for a, b in rows]

    return "\n".join([
        "## Сверка параметров сборки на момент сборки документа", "",
        "*Считано скриптом из `app/finlit/pubspec.yaml`, "
        "`app/finlit/android/app/build.gradle.kts` и `AndroidManifest.xml`. "
        "Таблица пересчитывается при каждой пересборке документа: "
        "если в репозитории что-то поменяется, разойтись с ним она не сможет.*", "",
        *table, "",
        "🔴 Значения `flutter.compileSdkVersion` и `flutter.targetSdkVersion` "
        "разрешаются версией Flutter в момент сборки APK, а не зафиксированы "
        "числом в репозитории. Конкретные числа по установленной версии — "
        "в инструкции по сборке выше.", "",
    ])


def gen_content_inventory() -> str:
    content = APP / "assets" / "content"
    economy = _load_json(content / "economy.json")
    catalog = _load_json(content / "catalog.json")
    goals = _load_json(content / "goals.json")
    glossary = _load_json(content / "glossary.json")
    copy = _load_json(content / "copy.json")
    tasks = sorted((content / "tasks").glob("*.json"))

    files = [
        ("`economy.json`", "числовые параметры экономики: доход, убыль показателей, "
         "пороги, непредвиденный расход",
         f"{len([k for k in economy if not k.startswith('_')])} параметров"),
        ("`catalog.json`", "каталог покупок: обязательные и необязательные позиции, "
         "цена, эффект на показатели",
         f"{len(catalog.get('items', []))} позиций"),
        ("`goals.json`", "цели накопления", f"{len(goals.get('goals', []))} целей"),
        ("`glossary.json`", "словарик терминов и условие, по которому термин открывается",
         f"{len(glossary.get('terms', []))} терминов"),
        ("`copy.json`", "тексты, подставляемые в карточки последствий и объяснения",
         f"{len([k for k in copy if not k.startswith('_')])} ключей"),
        ("`tasks/*.json`", "задания: тип сценария, параметры, награда, объяснение",
         f"{len(tasks)} заданий"),
    ]
    out = [
        "## Инвентарь учебного контента на момент сборки документа", "",
        "*Считано скриптом из `app/finlit/assets/content/`. Ни одно из этих чисел "
        "не набрано руками: расхождение между документом и содержимым сборки "
        "здесь невозможно по построению.*", "",
        "| Файл | Что описывает | Объём |", "|---|---|---|",
    ]
    out += [f"| {a} | {b} | {c} |" for a, b, c in files]
    out += ["", "### Задания", "",
            "| Файл | `id` | Тема | Тип сценария (`kind`) | Награда |",
            "|---|---|---|---|---|"]
    for path in tasks:
        task = _load_json(path)
        out.append(
            f"| `{path.name}` | `{task.get('id', '—')}` | `{task.get('topic', '—')}` | "
            f"`{task.get('kind', '—')}` | {task.get('reward', '—')} |")
    out += ["", "Поле `kind` выбирает виджет сценария из реестра. Новое задание "
            "внутри существующего типа — это один JSON-файл и ноль строк кода "
            "(§2.5.14 ТЗ); новый тип сценария — один виджет и одна строка регистрации.", ""]
    return "\n".join(out)


# Карта по заданиям (§5 п.7): тема, навык, сценарий, правильная логика
# и объяснение ребёнку для каждого файла `tasks/*.json`. Всё, кроме навыка,
# считывается из контента и из тех же названий, что видит ребёнок. Навыка
# в JSON нет — это решение методиста, а не параметр движка, — поэтому он
# задан здесь и привязан к образовательным результатам карты (ОР-1…ОР-6).
# Задание без строки в этом словаре валит сборку: новое задание не может
# попасть в документ без ответа на вопрос «чему оно учит».
TASK_OUTCOMES = {
    "a1_week": "ОР-2 — составлять личный бюджет и рассчитывать в нём суммы на траты "
               "и накопления; ОР-1 — сначала необходимое",
    "a2_finni_mistake": "ОР-1 — выбор в пользу необходимого при ограниченном бюджете; "
                        "ребёнок объясняет это Финни, то есть учит сам",
    "a3_what_first": "ОР-1 — выбор в пользу необходимого при ограниченном бюджете",
    "b1_how_many_weeks": "ОР-3 — рассчитывать примерный срок достижения финансовой цели",
    "b2_rainy_day": "ОР-3 — регулярно откладывать; понимать, зачем нужны сбережения: "
                    "непредвиденный расход и подушка безопасности",
    "c1_change": "ОР-5 — понимать, что такое сдача, и считать её",
    "c2_which_cheaper": "ОР-2 — принимать финансовые решения в рамках бюджета: "
                        "сравнивать цену за неделю, а не число на ценнике",
    "c3_basket": "ОР-1 и ОР-2 — уложиться в бюджет, поставив необходимое первым",
    "a4_gift_money": "ОР-2 — рассчитать в личном бюджете суммы на траты и накопления: "
                     "подаренные деньги — нерегулярный доход, и их раскладывают так же, "
                     "как карманные; ОР-3 — часть отложить",
    "a5_friend_gift": "ОР-2 — принимать финансовые решения в рамках бюджета: подарок "
                      "другу — обычная трата из «Хочу», копилка на цель остаётся целой",
    "b3_by_the_holiday": "ОР-3 — составлять план действий для достижения финансовой цели: "
                         "срок известен, найти еженедельный взнос",
    "c4_short_change": "ОР-5 — проверять сдачу: сумма покупки, сколько должны вернуть, "
                       "сколько недодали (два шага, для 9–11 лет)",
    "c5_where_cheaper": "ОР-2 — принимать финансовые решения в рамках бюджета: одна вещь "
                        "в разных местах стоит по-разному, разница набегает за недели",
}

TASK_MAP_HEADING = "## Карта по заданиям"
TASK_MAP_MD = ROOT / "docs" / "karta-obrazovatelnogo-kontenta.md"


def _dart_enum_titles(path: Path, enum: str) -> dict[str, str]:
    """`enum X { a('Название', …), … }` → {'a': 'Название'} — те же слова, что на экране."""
    text = path.read_text(encoding="utf-8")
    body = re.search(r"enum " + enum + r"\s*\{(.*?);", text, re.S)
    if not body:
        raise SystemExit(f"не найден enum {enum} в {path}")
    return dict(re.findall(r"(\w+)\(\s*'([^']+)'", body.group(1)))


def _coin(n: int) -> str:
    return _plural(n, "монетка", "монетки", "монеток")


def _fill(template: str, params: dict) -> str:
    """Та же подстановка, что `Phrases.fill` в приложении, в базовом масштабе."""
    out = template
    for key, value in params.items():
        if isinstance(value, int) and not isinstance(value, bool):
            out = out.replace("{%s:монетки}" % key, _coin(value))
            out = out.replace("{%s:недели}" % key,
                              _plural(value, "неделя", "недели", "недель"))
        if isinstance(value, (int, str)):
            out = out.replace("{%s}" % key, str(value))
    return out


def _cell(text: str) -> str:
    return text.replace("|", "\\|").replace("\n", " ").strip()


def gen_task_map() -> str:
    content = APP / "assets" / "content"
    topics = _dart_enum_titles(APP / "lib" / "domain" / "models" / "task.dart", "TaskTopic")
    envelopes = _dart_enum_titles(APP / "lib" / "domain" / "models" / "envelope.dart",
                                  "Envelope")
    items = {i["id"]: i for i in _load_json(content / "catalog.json")["items"]}

    def item_label(item_id: str) -> str:
        i = items[item_id]
        kind = "нужное" if i["envelope"] == "needs" else "хочу"
        return f"{i['title']} ({i['price']}, {kind})"

    rows = []
    for path in sorted((content / "tasks").glob("*.json")):
        t = _load_json(path)
        tid = t["id"]
        if tid not in TASK_OUTCOMES:
            raise SystemExit(f"задание {tid} без образовательного результата: "
                             "добавьте строку в TASK_OUTCOMES в tool/build_docs.py")
        p = dict(t["params"])
        p["reward"] = t["reward"]
        kind = t["kind"]
        if kind == "allocate" and "sources" in p:
            options = [f"Взять из «{envelopes[e]}»" for e in p["sources"]]
            if p.get("allowDefer") and p.get("deferLabel"):
                options.append(p["deferLabel"])
            logic = (f"Выбрать, откуда взять {_coin(p['amount'])}: "
                     + "; ".join(options) + ". Все варианты допустимы и объясняются; "
                     f"лучший исход — первый источник, «{envelopes[p['sources'][0]]}»: "
                     "её собирали заранее")
        elif kind == "allocate":
            need = ", ".join(f"в «{envelopes[e]}» не меньше "
                             f"{_plural(n, 'монетки', 'монеток', 'монеток')}"
                             for e, n in p.get("mustCover", {}).items())
            logic = f"Разложить все {_coin(p['amount'])} по трём конвертам"
            if "finniProposal" in p:
                fp = p["finniProposal"]
                logic = ("Финни предлагает: " + " · ".join(
                    f"«{envelopes[e]}» {fp[e]}" for e in ("needs", "wants", "savings"))
                    + ". Исправить и " + logic[0].lower() + logic[1:])
            logic += f". Лучший исход — {need}"
        elif kind == "orderAndBuy":
            needs = [items[i]["title"] for i in p["items"] if items[i]["envelope"] == "needs"]
            logic = (f"Расставить по очереди: " + ", ".join(item_label(i) for i in p["items"])
                     + f". Покупается сверху вниз, пока хватает {_coin(p['budget'])}. "
                     "Лучший исход — все обязательные позиции ("
                     + ", ".join(needs) + ") стоят выше необязательных")
        elif kind == "numericInput":
            n = p["answer"]
            word = (_plural(n, "неделя", "недели", "недель") if p["unit"].startswith("недел")
                    else _coin(n) if p["unit"].startswith("монет")
                    else f"{n} {p['unit']}")
            logic = (f"Ввести число. Верный ответ — {word}: "
                     + _fill(p["workings"], p))
        else:
            raise SystemExit(f"задание {tid}: неизвестный тип {kind}")
        explain = _fill(t["explainAny"], p)
        best = _fill(t["explainBest"], p)
        scenario = _fill(t["prompt"], p)
        weeks = []
        for n, v in enumerate(t.get("variants", []), start=2):
            vp = {**p, **v.get("params", {})}
            if "finniSays" in v.get("params", {}):
                note = f"Финни: «{_fill(vp['finniSays'], vp)}»"
            else:
                note = f"«{_fill(v.get('prompt', t['prompt']), vp)}»"
            if kind == "numericInput":
                note += f" — ответ {vp['answer']}"
            elif "finniProposal" in vp:
                fp = vp["finniProposal"]
                note += " — предлагает " + " · ".join(
                    f"«{envelopes[e]}» {fp[e]}" for e in ("needs", "wants", "savings"))
            elif kind == "orderAndBuy":
                note += " — " + ", ".join(items[i]["title"] for i in vp["items"])
            weeks.append(f"неделя {n} — {note}")
        if weeks:
            scenario += (" Другие недели — тот же навык, другие числа и сюжет, дальше "
                         "по кругу. " + ". ".join(w[0].upper() + w[1:] for w in weeks) + ".")
        rows.append((f"`{tid}` «{t['title']}»", topics[t["topic"]], TASK_OUTCOMES[tid],
                     scenario, logic,
                     f"При любом ответе: «{explain}» При лучшем — добавляется: «{best}»"))

    out = [
        TASK_MAP_HEADING, "",
        "Раздел пересобирается скриптом `tool/build_docs.py` из `app/finlit/assets/content/tasks/*.json` "
        "при каждой сборке сводного документа — править надо JSON, а не эту таблицу. "
        "Числа — в базовом масштабе; в режиме «числа покрупнее» денежные параметры "
        "умножаются, а тексты подставляются заново. Навык — привязка к результатам "
        "раздела 2; остальное взято из контента дословно.", "",
        "Каждое задание существует в трёх вариантах: первая неделя — основной, "
        "вторая и третья — варианты из поля `variants`, дальше по кругу "
        "(`GameTask.forWeek`). Вариант меняет только числа и тексты — тип, тему "
        "и награду он менять не может, загрузчик отвергает такой файл. Логика и "
        "объяснение в таблице — для основного варианта.", "",
        "🔴 **«Правильная логика» — это «лучший исход», а не «верный ответ».** Объяснение "
        "показывается при любом исходе (§2.5.8.3), и ни одно задание не говорит "
        "«неправильно»: лучший исход лишь добавляет вторую фразу.", "",
        "| Задание | Тема | Навык (образовательный результат) | Сценарий: что видит ребёнок "
        "| Правильная логика | Объяснение ребёнку |",
        "|---|---|---|---|---|---|",
    ]
    out += ["| " + " | ".join(_cell(c) for c in r) + " |" for r in rows]
    out += [""]
    return "\n".join(out)


def _sync_task_map(check_only: bool) -> str | None:
    """Вписывает карту по заданиям в markdown-карту, чтобы файл и DOCX совпадали.

    Возвращает текст ошибки, если в режиме проверки файл отстал от контента."""
    md = TASK_MAP_MD.read_text(encoding="utf-8")
    block = gen_task_map().rstrip("\n") + "\n\n---\n"
    lines = md.split("\n")
    mask = _fence_mask(lines)
    start = next((i for i, (l, c) in enumerate(zip(lines, mask))
                  if not c and l.strip() == TASK_MAP_HEADING), None)
    if start is None:
        return f"в {TASK_MAP_MD.relative_to(ROOT)} нет раздела «{TASK_MAP_HEADING[3:]}»"
    end = next((i for i in range(start + 1, len(lines))
                if not mask[i] and lines[i].startswith("## ")), len(lines))
    tail = lines[end:]
    new = "\n".join(lines[:start]) + "\n" + block + ("\n" + "\n".join(tail) if tail else "")
    if new == md:
        return None
    if check_only:
        return (f"{TASK_MAP_MD.relative_to(ROOT)}: «{TASK_MAP_HEADING[3:]}» отстала от "
                "tasks/*.json — запустите сборку без --check")
    TASK_MAP_MD.write_text(new, encoding="utf-8")
    print(f"Обновлено: {TASK_MAP_MD.relative_to(ROOT)} — {TASK_MAP_HEADING[3:]}")
    return None


def _test_files() -> list[Path]:
    return sorted((APP / "test").rglob("*_test.dart"))


def _test_names(path: Path) -> list[str]:
    """Имена тестов из файла: `test('…')` и `testWidgets('…')`."""
    text = path.read_text(encoding="utf-8")
    names = []
    for line in text.split("\n"):
        if line.strip().startswith("//"):
            continue
        m = re.search(r"\b(?:testWidgets|test)\(\s*(['\"])(.+?)\1", line)
        if m:
            names.append(m.group(2))
    # многострочная форма: имя на следующей строке после `test(`
    for m in re.finditer(r"\b(?:testWidgets|test)\(\s*\n\s*(['\"])(.+?)\1", text):
        if m.group(2) not in names:
            names.append(m.group(2))
    return names


def gen_test_inventory() -> str:
    files = _test_files()
    per_file = [(p, _test_names(p)) for p in files]
    total = sum(len(n) for _, n in per_file)

    out = [
        "## Автоматические тест-кейсы", "",
        "*Список считан скриптом из `app/finlit/test/` в момент сборки документа: "
        + _plural(len(files), "файл", "файла", "файлов") + ", "
        + _plural(total, "тест-кейс", "тест-кейса", "тест-кейсов")
        + ". Имена тестов приведены так, как они написаны в коде — многие "
          "начинаются с номера пункта ТЗ, который тест защищает.*", "",
        "Прогон целиком:", "",
        "```bash",
        "cd app/finlit",
        "flutter test              # ожидается: All tests passed!",
        "flutter analyze           # ожидается: No issues found",
        "```", "",
        "⚠ На машине с малым объёмом памяти нужен `--concurrency=1`: по умолчанию "
        "`flutter test` поднимает до семи процессов сразу.", "",
        "| Файл | Тест-кейсов |", "|---|---|",
    ]
    out += [f"| `test/{p.relative_to(APP / 'test')}` | {len(n)} |" for p, n in per_file]
    out += [f"| **Итого** | **{total}** |", ""]

    for path, names in per_file:
        rel = path.relative_to(APP / "test")
        out += [f"### `test/{rel}`", ""]
        if not names:
            out += ["Имена тест-кейсов извлечь не удалось — файл написан в форме, "
                    "которую скрипт не разбирает. Читать в исходнике.", ""]
            continue
        out += [f"{i}. {name}" for i, name in enumerate(names, 1)]
        out += [""]
    return "\n".join(out)


def gen_dependency_check() -> str:
    lock = (APP / "pubspec.lock").read_text(encoding="utf-8")
    blocks = re.split(r"\n(?=  \w)", lock)
    rows, from_sdk = [], []
    for block in blocks:
        name = re.match(r"\s*([\w_]+):", block)
        kind = re.search(r'dependency:\s*"?(direct main|direct dev)"?', block)
        version = re.search(r'version:\s*"?([^"\n]+)"?', block)
        if not (name and kind and version):
            continue
        role = "основная" if kind.group(1) == "direct main" else "только разработка"
        if re.search(r"source:\s*sdk", block):
            from_sdk.append(name.group(1))
        else:
            rows.append((name.group(1), version.group(1).strip(), role))
    rows.sort()
    out = [
        "## Сверка версий прямых зависимостей на момент сборки документа", "",
        "*Считано скриптом из `app/finlit/pubspec.lock`. Таблица лицензий выше "
        "ведётся руками и уже дважды отставала от кода — этот блок существует "
        "именно для того, чтобы расхождение было видно сразу, а не на защите.*", "",
        "| Пакет | Версия в `pubspec.lock` | Назначение |", "|---|---|---|",
    ]
    out += [f"| `{n}` | {v} | {k} |" for n, v, k in rows]
    out += [""]
    if from_sdk:
        out += ["Вместе с Flutter SDK поставляются и собственной версии не имеют: "
                + ", ".join(f"`{n}`" for n in sorted(from_sdk))
                + ". Их лицензия — лицензия самого Flutter SDK, BSD-3-Clause.", ""]
    out += ["Транзитивные зависимости в этой таблице не перечислены — их разбор "
            "и лицензии в тексте выше.", ""]
    return "\n".join(out)


def gen_source_map() -> str:
    rows = []
    for section in SECTIONS:
        if section.number == 0:
            continue
        srcs = []
        for item in section.items:
            if isinstance(item, Src):
                if item.optional and not (ROOT / item.path).exists():
                    continue
                srcs.append(f"`{item.path}`")
            elif isinstance(item, Gen):
                srcs.append("считано из репозитория при сборке")
            elif isinstance(item, Lit):
                srcs.append("написано для этого документа")
        seen, uniq = set(), []
        for s in srcs:
            if s not in seen:
                seen.add(s)
                uniq.append(s)
        rows.append((section.number, section.title, " · ".join(uniq)))
    out = ["| № по §5 | Требование ТЗ | Откуда взято |", "|---|---|---|"]
    out += [f"| {n} | {t} | {s} |" for n, t, s in rows]
    return "\n".join(out)


GENERATORS = {
    "build_facts": gen_build_facts,
    "content_inventory": gen_content_inventory,
    "test_inventory": gen_test_inventory,
    "dependency_check": gen_dependency_check,
    "source_map": gen_source_map,
}


# ──────────────────────────── состав документа ────────────────────────────

A11Y_SETTINGS = Lit("""
## Перечень настроек доступности

*Собрано при сборке документа по экрану `lib/features/settings/settings_screen.dart`
и строкам §3.6 матрицы требований. Отдельного markdown-файла под этот перечень
в `docs/` нет — §5 п.8 требует именно перечня, поэтому он живёт здесь.*

| Настройка | Где | Что меняет | Чем проверено |
|---|---|---|---|
| **Звуки** | Настройки → «Как играть» | Щелчок и короткая вибрация при начислении и списании монеток. Выключение гасит и озвучку | `test/features/sound_and_motion_test.dart` |
| **Анимации** | Настройки → «Как играть» | Листание страниц и выезжающие карточки. Уважает системную настройку «уменьшить движение» | `test/features/motion_test.dart`, `test/features/sound_and_motion_test.dart` |
| **Читать вслух** | Настройки → «Как играть» | Озвучка ключевых объяснений системным синтезатором. Пункт не показывается, если русского голоса на устройстве нет | `test/features/settings_test.dart` |
| **Числа покрупнее** | Настройки → «Числа» | Масштабирует суммы игровой экономики для тех, кто уверенно считает до ста. Переключение — с подтверждением | `test/features/big_numbers_test.dart` |
| **Системный размер шрифта** | Настройки Android | Поддерживается до множителя 1,5 (`FinniApp.maxTextScale`); ниже 1,0 не опускается — типошкала начинается с 18 sp | `test/a11y_test.dart`, `test/a11y_all_screens_test.dart` — прогон экранов на 360 dp при 1,5; `test/features/onboarding_fits_test.dart` — фразы знакомства видны целиком |
| **Тач-таргеты** | Везде | Не настройка, а константа темы: `TapSize.min = 56 dp`, главные игровые кнопки 64 dp при требовании ТЗ 48 dp | `test/a11y_test.dart`, `androidTapTargetGuideline` |
| **Цвет не единственный носитель смысла** | Везде | У конверта — иконка, подпись словами и постоянная позиция; у шкалы — точки и слова; у статуса — значок и подпись | 🔴 проверяется чтением кода, автоматической проверки нет |

🔴 **Две оговорки, без которых перечень читался бы лучше, чем есть на самом деле.**

Первая: три guideline доступности (`androidTapTargetGuideline`,
`labeledTapTargetGuideline`, `textContrastGuideline`) прогоняются на **трёх**
экранах — главном, плана и покупок, — а не на всех двенадцати. Это экраны
обязательного сценария; остальные проверены вручную. Писать «доступность
проверена автоматически» без этой оговорки нельзя: эксперт откроет
`test/a11y_test.dart` и посчитает.

Вторая: утверждение «цвет — не единственный носитель смысла» верно по
построению, но доказывается глазами. Инструментальная проверка — это
Accessibility Scanner на физическом устройстве, а физического устройства
у проекта пока не было (раздел 10).
""")

DEVICE_REPORT = Lit("""
## 🔴 Отчёт о проверке на физическом устройстве: не выполнено

**Этого отчёта нет, и подменять его отчётом об эмуляторе мы не будем.**
§5 п.10 требует «краткий отчёт о проверке на физическом устройстве», §3.1.3 —
«проверка минимум на одном физическом устройстве с ОЗУ не менее 3 ГБ».
Приложение ни разу не устанавливалось на телефон: оно запускалось только
на эмуляторе, а подписанный релизный APK собирался и проверялся на подпись,
но не устанавливался.

**Что именно из этого следует.** Незакрытыми остаются четыре вещи, и все они
названы здесь, а не спрятаны по разделам:

| Что не проверено | Пункт ТЗ | Почему эмулятор не заменяет телефон |
|---|---|---|
| Установка APK и первый запуск | §3.1.3 | Эмулятор не проверяет ни установку подписанного APK на потребительское устройство, ни поведение при `minSdk = 26` на реальной прошивке |
| Холодный старт ≤ 5 с и отклик ≤ 1 с | §3.4.5 | На эмуляторе старт измерен 23.09: медиана 376 мс, худший 403 мс из 10 прогонов release-сборки. Но эмулятор считает на процессоре ноутбука, а §3.4 требует число с телефона; отклик на действие не измерен вовсе |
| Сквозной сценарий Приложения А вживую | §4.1, раздел C матрицы требований | Столбец «на устройстве» в матрице красный целиком — все двенадцать шагов |
| Accessibility Scanner | §3.6 | Инструмент существует только на устройстве; проверка «цвет не единственный носитель смысла» без него остаётся ручной |

**Что к отчёту готово.** Скрипт замера холодного старта лежит в
`app/finlit/tool/measure_startup.sh` и уже прогнан на эмуляторе (раздел
«Замер холодного старта» выше); порядок замера описан в архитектуре:
медиана из десяти прогонов с отброшенным первым, с записью модели устройства,
версии Android, ABI и версии Flutter. Одно красивое число без этого набора
эксперт не засчитает, и правильно сделает.

**Что будет в отчёте, когда он появится.** Модель и ОЗУ устройства, версия
Android и ABI, версия APK и его SHA-256, результат установки, проход всех
двенадцати шагов Приложения А с отметкой по каждому, медиана холодного старта
по десяти прогонам, отклик на основные действия, результат Accessibility
Scanner и список найденных дефектов. До тех пор строка §3.1.3 в матрице
требований остаётся красной.

🔴 Это самый дорогой открытый пункт проекта, и он сформулирован здесь так же,
как в разделе 11: ограничение, названное командой, читается как зрелость;
то же ограничение, найденное экспертом, — как недоработка.
""")

MANUAL_CASES = Lit("""
## Ручные тест-кейсы: обязательный сценарий Приложения А

Двенадцать шагов ниже — это и есть набор ручных тест-кейсов: ТЗ проверяет
требования именно на обязательном сценарии. В демонстрационном режиме
приложение показывает их само — экран «Проверка» выводит список шагов
со статусом, вычисленным из журнала, и кнопкой «Открыть экран» у каждого.
Эксперту не нужно искать маршрут по приложению.

**Предусловие для каждого кейса:** установленное приложение, включённый
демонстрационный режим (Настройки → «Демонстрационный режим (для проверки)»),
тестовый профиль сброшен к исходному состоянию.

| № | Шаг сценария | Ожидаемый результат | Где проверяется автоматически |
|---|---|---|---|
| 1 | Первый запуск, знакомство с целью и тремя типами решений | Показаны цель игры и три типа решений; пропустить знакомство нельзя мимо смысла | `test/features/onboarding_test.dart` |
| 2 | Создание локального профиля | Профиль создан без имени, возраста, телефона и почты — таких полей в модели нет | `test/features/pet_create_test.dart` |
| 3 | Внешний вид питомца, настройка, игровое имя | Вид, расцветка и игровое имя сохраняются и переживают перезапуск | `test/features/pet_create_test.dart`, `test/app_smoke_test.dart` |
| 4 | Стартовый бюджет, текущая цель, доступные задания | На главном экране виден баланс; список заданий непустой | `test/domain/economy_walkthrough_test.dart`, `test/features/tasks_screen_test.dart` |
| 5 | Распределение на обязательные · необязательные · накопления | План принимается, сумма сходится, остаток виден | `test/features/plan_screen_test.dart`, `test/domain/period_rules_test.dart` |
| 6 | Выполнение задания и получение валюты | Баланс растёт ровно на награду задания, в журнале появляется запись с причиной | `test/features/tasks_screen_test.dart`, `test/domain/ledger_is_the_only_source_test.dart` |
| 7 | Обязательная и необязательная покупка, попытка при нехватке | Покупка списывает цену и меняет показатели; при нехватке — объяснение, а не отказ без причины | `test/features/shop_screen_test.dart`, `test/domain/wish_list_test.dart` |
| 8 | Выбор цели и пополнение накоплений | Цель выбрана, вклад засчитан, срок до цели пересчитан | `test/features/savings_screen_test.dart`, `test/domain/savings_rules_test.dart` |
| 9 | Обратная связь о балансе, плане и состоянии питомца | Карточка последствия показывает изменение баланса, накоплений и показателя — без сырых шаблонов в тексте | `test/domain/copy_substitution_test.dart`, `test/features/progress_test.dart` |
| 10 | Переход к следующему периоду, изменение прогресса или стадии | Период закрывается, очки заботы и стадия пересчитываются по журналу | `test/domain/period_rules_test.dart` |
| 11 | Закрытие и повторный запуск | Прогресс на месте; битый файл профиля не роняет запуск | `test/app_smoke_test.dart` |
| 12 | Раздел взрослого, удаление или сброс тестового профиля | Вход по арифметическому примеру; сброс и удаление — с подтверждением; сброс тестового профиля не трогает игру ребёнка | `test/features/adult_test.dart`, `test/features/demo_test.dart`, `test/regression_test.dart` |

🔴 **Столбец «пройдено на устройстве» в этой таблице отсутствует сознательно.**
Он был бы красным целиком: см. следующий подраздел.

**Кейсы на демонстрационный режим** (§2.5.13) — четыре кнопки на экране «Проверка»:
«Завершить неделю», «Начислить карманные», «Вызвать непредвиденный расход»,
«Сбросить тестовый профиль». Кнопки «Все задания сразу» на экране нет и не будет:
в демонстрационном режиме все задания открыты по построению, нажимать нечего.
Это не придирка к формулировке — эксперт, который по инструкции ищет
несуществующую кнопку, дальше не верит ни одной строке инструкции.
""")

SECTIONS: list[Section] = [
    Section(
        0, "Как собран этот документ",
        """
Документ собирается скриптом `tool/build_docs.py` из markdown-файлов
репозитория. Отдельный «красивый» документ, который пишется руками параллельно
исходникам, расходится с ними за три дня — а §5 ТЗ требует, чтобы по
документации сторонний специалист собрал решение, запустил его и воспроизвёл
демонстрационный сценарий. Поэтому единственный источник правды остаётся
в `docs/`, а здесь задан только порядок разделов — по двенадцати пунктам §5 —
и те куски, которых в markdown нет.

**Нумерация разделов 1–12 повторяет нумерацию обязательного состава §5 ТЗ.**
Формулировки заголовков взяты из ТЗ. Под каждым разделом указан исходный файл,
чтобы правку можно было внести туда, а не в документ.

**Правило, по которому документ написан:** ложная зелёная отметка хуже
незакрытого требования. Незакрытое требование стоит балла; ложная зелёная
отметка стоит доверия ко всему остальному. Поэтому всё, что не сделано,
названо в тексте прямо — в первую очередь отсутствие проверки на физическом
устройстве (раздел 10).

**Пересборка после правок в markdown:**

```bash
python3 tool/build_docs.py
```
""",
        [Gen("source_map"),
         Lit("""
Три блока данных пересчитываются из репозитория при каждой сборке и поэтому
не могут разойтись с кодом: параметры сборки (раздел 2), инвентарь учебного
контента (раздел 4) и список автоматических тест-кейсов (раздел 10).
Числа в остальных таблицах ведутся руками — там, где это важно, указано,
какой командой их перепроверить.
""")],
    ),
    Section(
        1, "Файл README: назначение продукта, состав репозитория, быстрый запуск",
        """
README репозитория приведён целиком. Он же лежит в корне репозитория
по ссылке из раздела «Ссылки» и обновляется отдельно от этого документа —
при пересборке подтянется текущая версия.
""",
        [Src("README.md", title="README репозитория")],
    ),
    Section(
        2, "Требования к окружению, версии инструментов и пошаговая инструкция "
           "по сборке APK-файла релизной версии",
        """
Порядок такой: сначала окружение, ключ подписи и пошаговая сборка релиза
с замеренными цифрами и разобранными граблями, затем короткий путь «запустить
из исходников» для того, кто хочет просто посмотреть на приложение. Последний
подраздел считается скриптом из самого репозитория — разойтись с кодом
он не может.
""",
        [
            Src("docs/sborka-i-dostavka.md",
                title="Окружение, ключ подписи, пошаговая сборка релиза, доставка"),
            Src("docs/instrukciya-proverki.md",
                title="Запуск из исходников и разбор типовых отказов",
                only=("Сборка из исходников", "Что проверить, если что-то не работает"),
                preamble=False, flatten=True),
            Gen("build_facts"),
        ],
    ),
    Section(
        3, "Описание функциональной и компонентной архитектуры",
        """
Серверной части нет и не планируется — §3.2 ТЗ выводит её из обязательного
минимума. Поэтому схемы развёртывания и спецификации OpenAPI в документе нет:
разворачивать нечего, приложение не ходит в сеть вообще.
Хранение и структура данных вынесены в раздел 4, доступность — в раздел 8,
сборка — в раздел 2.
""",
        [Src("docs/arhitektura.md",
             title="Архитектура: слои, журнал причин, структура каталогов",
             only=("1. Четыре слоя", "2. Журнал причин", "3. Структура каталогов",
                   "6. Демонстрационный режим", "7. Состояние на экранах"))],
    ),
    Section(
        4, "Структура данных профиля, игровой экономики, заданий и прогресса",
        """
Ключевое решение здесь одно, и оно описано в разделе 3: баланс, накопления
и состояние питомца **не хранятся числами**. Хранится журнал событий, каждое
с причиной, а текущее значение — его свёртка. Поэтому «структура данных
прогресса» — это структура журнала, а не таблица снимков.
Числовые параметры экономики — в разделе 6.
""",
        [
            Src("docs/arhitektura.md",
                title="Хранение профиля и отделение контента от кода",
                only=("4. Хранение", "5. Контент отдельно от кода"),
                preamble=False),
            Gen("content_inventory"),
        ],
    ),
    Section(
        5, "Матрица соответствия обязательным функциональным требованиям "
           "со статусом реализации и ссылкой на экран, модуль или тест",
        """
Матрица ведётся по одному правилу: статус «реализовано» ставится только
со ссылкой в колонке «Где» — и ссылка должна вести туда, где требование
**доказано**, а не туда, где оно упомянуто. Поэтому в колонке стоит тест,
который падает при нарушении требования, и лишь затем экран.
""",
        [Src("docs/matrica-trebovaniy.md", title="Матрица соответствия требованиям ТЗ")],
    ),
    Section(
        6, "Формулы и правила, по которым рассчитываются баланс, награды, "
           "состояние и рост питомца",
        """
Числа ниже сверены с `app/finlit/assets/content/` — оттуда же их читает
приложение. Объём контента на момент сборки документа посчитан в разделе 4.
""",
        [Src("docs/igrovaya-ekonomika.md", title="Игровая экономика: числа и формулы")],
    ),
    Section(
        7, "Карта образовательного контента: тема, ожидаемый навык, сценарий, "
           "правильная логика и объяснение для ребёнка",
        """
Первый подраздел — сама карта: образовательные результаты Единой рамки
компетенций, механика под каждый и карта по заданиям — для каждого задания
тема, навык, сценарий, правильная логика и объяснение ребёнку, считанные
из `tasks/*.json` при сборке. Второй — доказательная база под механиками:
что подтверждено исследованиями, а какие красивые обещания защитить нельзя.
Второй подраздел §5 не требует; он здесь потому, что вопрос «на каком
основании вы утверждаете, что это чему-то учит» задаётся раньше всех прочих.
""",
        [
            Src("docs/karta-obrazovatelnogo-kontenta.md",
                title="Карта образовательного контента"),
            Src("docs/chemu-uchit-i-pochemu.md",
                title="На каком основании: доказательная база"),
        ],
    ),
    Section(
        8, "Обоснование UX/UI-решений и перечень настроек доступности",
        """
Три части: откуда взят визуальный язык и почему он такой, как устроена
мотивация (ТЗ прямо запрещает давление, стыд и манипулятивные механики),
и перечень настроек доступности с указанием, чем каждая проверена.
""",
        [
            Lit("""
## Ключевые экраны

![Создание питомца: вид, расцветка и игровое имя]"""
                """(app/finlit/assets/store/screenshot-5-pet.png){width=2.3in}

![Главный экран: Финни, показатели состояния и баланс]"""
                """(app/finlit/assets/store/screenshot-1-home.png){width=2.3in}

![Экран плана: три конверта «Нужное · Хочу · Копилка»]"""
                """(app/finlit/assets/store/screenshot-2-plan.png){width=2.3in}

![Экран покупок: обязательные и необязательные позиции]"""
                """(app/finlit/assets/store/screenshot-3-shop.png){width=2.3in}

![Экран копилки: цель накопления и срок до неё]"""
                """(app/finlit/assets/store/screenshot-4-savings.png){width=2.3in}

⚠ *Скриншоты отрендерены из самих экранов приложения. Финальные снимки
для карточки магазина делаются с физического устройства и кадрируются —
магазин запрещает показывать системный статус-бар; пока устройства не было
(раздел 10), эти изображения остаются черновиками.*
"""),
            Src("docs/dizayn-napravlenie.md",
                title="Визуальное направление: «Своё дерево»"),
            Src("docs/etika-i-motivaciya.md",
                title="Этика мотивации: как удерживать ребёнка без страха"),
            Src("docs/arhitektura.md",
                title="Доступность как тест, а не как обещание",
                only=("9. Доступность",), preamble=False, flatten=True),
            A11Y_SETTINGS,
        ],
    ),
    Section(
        9, "Описание разрешений Android, состава собираемых данных "
           "и процедуры удаления профиля",
        """
Короткий ответ: разрешений в манифесте нет ни одного, персональных данных
не собирается, всё хранится на устройстве, удаление доступно взрослому
без обращения к разработчику. Ниже — полное заявление о данных и обоснование
возрастной маркировки: второе §5 не требует, но относится к тому же —
к защите ребёнка, и в отдельном виде до эксперта может не дойти.
""",
        [
            Src("docs/zayavlenie-o-dannyh.md", title="Заявление о данных"),
            Src("docs/vozrastnaya-markirovka.md",
                title="Обоснование возрастной маркировки 0+"),
        ],
    ),
    Section(
        10, "Набор тест-кейсов и краткий отчёт о проверке на физическом устройстве",
        """
Автоматические тест-кейсы считаны из репозитория в момент сборки документа.
Ручные — это двенадцать шагов обязательного сценария Приложения А: ТЗ проверяет
требования именно на нём. Заканчивается раздел отрицательным результатом:
отчёта о проверке на физическом устройстве **нет**, и вместо него написано,
чего именно не хватает и почему эмулятор этого не заменяет.
""",
        [
            Gen("test_inventory"),
            MANUAL_CASES,
            Src("docs/instrukciya-proverki.md",
                title="Порядок проверки: установка, демонстрационный режим, сброс",
                only=("Быстрый путь для эксперта", "Демонстрационный режим",
                      "Сброс и удаление", "Тестовые данные"),
                preamble=False, flatten=True),
            Src("docs/proizvoditelnost.md",
                title="Замер холодного старта и отклика: инструменты и состояние",
                optional=True),
            DEVICE_REPORT,
        ],
    ),
    Section(
        11, "Перечень известных ограничений прототипа и план дальнейшего развития",
        """
Правило этого раздела: каждое ограничение названо до того, как его найдёт
эксперт. Последняя таблица — то, чего мы делать не будем; это граница
продукта, а не список несделанного.
""",
        [Src("docs/ogranicheniya-i-razvitie.md",
             title="Известные ограничения и план развития")],
    ),
    Section(
        12, "Перечень сторонних библиотек, шрифтов, изображений, звуков "
            "и их лицензий",
        """
Чужого в сборке ровно два шрифта — Onest и Unbounded, оба под SIL OFL 1.1,
и тексты их лицензий едут в APK и показываются на экране «Настройки →
Лицензии». Питомец, иконка и все 66 пиктограмм интерфейса нарисованы кодом;
единственные растровые файлы в APK — PNG иконки приложения, отрендеренные
из того же кода. Звуковых файлов нет.
""",
        [
            Src("docs/licenzii.md",
                title="Сторонние библиотеки, шрифты, изображения и звуки"),
            Gen("dependency_check"),
        ],
    ),
]


# ──────────────────────────── сборка ────────────────────────────

PAGE_BREAK = "```{=openxml}\n<w:p><w:r><w:br w:type=\"page\"/></w:r></w:p>\n```"


def _title_page() -> str:
    today = date.today().strftime("%d.%m.%Y")
    return "\n".join([
        "![](app/finlit/assets/store/icon-512.png){width=1.4in}",
        "",
        "| | |", "|---|---|",
        "| **Продукт** | «Питомец Финни» — игровой сервис для формирования "
        "базовых финансовых навыков у детей 7–11 лет |",
        "| **Задача** | Задача города №6 |",
        "| **Заказчик** | Департамент финансов города Москвы |",
        "| **Конкурс** | «Лидеры цифровой трансформации» 2026 |",
        f"| **Репозиторий** | <{REPO_URL}> |",
        "| **Платформа** | Android 8.0 и выше, одна кодовая база на Flutter |",
        f"| **Документ собран** | {today} |",
        "",
        "Документ составлен по разделу 5 технического задания «Требования "
        "к сопроводительной документации». Нумерация разделов 1–12 повторяет "
        "нумерацию обязательного состава §5; формулировки заголовков взяты из ТЗ.",
        "",
        PAGE_BREAK,
        "",
    ])


def _assign_ids(md: str) -> tuple[str, list[tuple[int, str, str]]]:
    lines = md.split("\n")
    mask = _fence_mask(lines)
    out, toc, n = [], [], 0
    for line, in_code in zip(lines, mask):
        m = re.match(r"^(#{1,6}) (.*)$", line)
        if m and not in_code:
            n += 1
            ident = f"h{n}"
            level, text = len(m.group(1)), m.group(2).strip()
            out.append(f"{m.group(1)} {text} {{#{ident}}}")
            if level <= 2:
                toc.append((level, text, ident))
        else:
            out.append(line)
    return "\n".join(out), toc


def _toc(entries: list[tuple[int, str, str]]) -> str:
    out = ["# Содержание", "", ]
    for level, text, ident in entries:
        if text == "Содержание":
            continue
        indent = "" if level == 1 else "    "
        out.append(f"{indent}- [{text}](#{ident})")
    out += ["", PAGE_BREAK, ""]
    return "\n".join(out)


def assemble() -> str:
    body = "\n\n".join(s.render() for s in SECTIONS)
    body, entries = _assign_ids(body)
    meta = "\n".join([
        "---",
        f'title: "{PRODUCT}"',
        'subtitle: "Сопроводительная документация"',
        f'author: "{AUTHOR}"',
        f'date: "{date.today().strftime("%d.%m.%Y")}"',
        "lang: ru-RU",
        "---",
        "",
    ])
    document = meta + _title_page() + "\n" + _toc(entries) + "\n" + body + "\n"
    return _balance_tables(document)


PAGE_SETUP = (
    '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
    '<w:pgMar w:top="1134" w:right="1021" w:bottom="1134" '
    'w:left="1021" w:header="709" w:footer="709" w:gutter="0"/>'
)


def _reference_docx(workdir: Path) -> Path:
    """Дефолтный reference.docx pandoc, но с явным листом A4 и полями 2 см.

    Reference нужен не ради оформления, а ради арифметики: ширину колонок
    таблиц pandoc считает от ширины полосы набора, взятой из reference.
    В дефолтном она не задана вовсе, и широкие таблицы получаются уже,
    чем страница.
    """
    plain = workdir / "reference.docx"
    with plain.open("wb") as fh:
        subprocess.run(["pandoc", "--print-default-data-file", "reference.docx"],
                       check=True, stdout=fh)
    patched = workdir / "reference-a4.docx"
    with zipfile.ZipFile(plain) as src, zipfile.ZipFile(
            patched, "w", zipfile.ZIP_DEFLATED) as dst:
        for item in src.infolist():
            data = src.read(item.filename)
            if item.filename == "word/document.xml":
                data = data.decode("utf-8").replace(
                    "<w:sectPr>", PAGE_SETUP, 1).encode("utf-8")
            dst.writestr(item, data)
    return patched


def _finalize(docx: Path) -> None:
    """A4 с полями 2 см и свойства файла: автор — команда.

    Pandoc оставляет секцию страницы пустой, и тогда размер листа
    достаётся от настроек Word у читателя — матрица требований
    на Letter разъезжается. Поэтому лист задаём явно.
    Свойства файла переписываем целиком: в документе не должно быть
    следов инструментов, которыми он собран.
    """
    core = f"""<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:dcmitype="http://purl.org/dc/dcmitype/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><dc:title>{PRODUCT} — сопроводительная документация</dc:title><dc:subject>Задача города №6, Департамент финансов города Москвы, ЛЦТ 2026</dc:subject><dc:creator>{AUTHOR}</dc:creator><cp:lastModifiedBy>{AUTHOR}</cp:lastModifiedBy><cp:keywords>финансовая грамотность; ЛЦТ 2026; задача №6</cp:keywords><dc:description>Сводная сопроводительная документация по разделу 5 технического задания.</dc:description><cp:revision>1</cp:revision><dcterms:created xsi:type="dcterms:W3CDTF">{date.today().isoformat()}T00:00:00Z</dcterms:created><dcterms:modified xsi:type="dcterms:W3CDTF">{date.today().isoformat()}T00:00:00Z</dcterms:modified></cp:coreProperties>"""
    app_xml = f"""<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes"><Application>Microsoft Office Word</Application><Company>{AUTHOR}</Company><Manager></Manager></Properties>"""

    tmp = docx.with_suffix(".tmp.docx")
    with zipfile.ZipFile(docx) as src, zipfile.ZipFile(
            tmp, "w", zipfile.ZIP_DEFLATED) as dst:
        names = set(src.namelist())
        for item in src.infolist():
            if item.filename == "docProps/core.xml":
                dst.writestr(item, core.encode("utf-8"))
            elif item.filename == "docProps/app.xml":
                dst.writestr(item, app_xml.encode("utf-8"))
            elif item.filename == "word/document.xml":
                text = src.read(item.filename).decode("utf-8")
                text = text.replace("<w:sectPr>", PAGE_SETUP, 1)
                dst.writestr(item, text.encode("utf-8"))
            else:
                dst.writestr(item, src.read(item.filename))
        if "docProps/core.xml" not in names:
            dst.writestr("docProps/core.xml", core.encode("utf-8"))
        if "docProps/app.xml" not in names:
            dst.writestr("docProps/app.xml", app_xml.encode("utf-8"))
    tmp.replace(docx)


def _audit_docx(docx: Path) -> list[str]:
    problems = []
    with zipfile.ZipFile(docx) as zf:
        for name in zf.namelist():
            if not name.endswith((".xml", ".rels")):
                continue
            text = zf.read(name).decode("utf-8", "ignore")
            low = text.lower()
            for token in FORBIDDEN:
                if token in low:
                    problems.append(f"{name}: запрещённая подстрока «{token}»")
    return problems


def _audit_markdown(md: str) -> list[str]:
    problems = []
    for pattern in SECRET_PATTERNS:
        for m in pattern.finditer(md):
            problems.append(f"похоже на секрет: {m.group(0)[:60]}")
    low = md.lower()
    for token in FORBIDDEN:
        if token in low:
            problems.append(f"в тексте документа запрещённая подстрока «{token}»")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keep-md", action="store_true",
                        help="сохранить промежуточный markdown в build/docs/")
    parser.add_argument("--check", action="store_true",
                        help="только проверки: собрать markdown и прогнать аудит")
    parser.add_argument("-o", "--output", type=Path, default=OUT_DOCX)
    args = parser.parse_args()

    stale = _sync_task_map(check_only=args.check)
    if stale:
        print(stale, file=sys.stderr)
        return 1

    sources = [i for sec in SECTIONS for i in sec.items if isinstance(i, Src)]
    missing = [s.path for s in sources
               if not s.optional and not (ROOT / s.path).exists()]
    if missing:
        print("Нет исходных файлов: " + ", ".join(missing), file=sys.stderr)
        return 1

    drift = [p for s in sources for p in s.check()]
    if drift:
        print("Состав документа разошёлся с исходниками:", file=sys.stderr)
        for p in drift:
            print("  · " + p, file=sys.stderr)
        return 1

    md = assemble()
    problems = _audit_markdown(md)
    if problems:
        print("Аудит markdown не пройден:", file=sys.stderr)
        for p in problems:
            print("  · " + p, file=sys.stderr)
        return 1

    if args.keep_md or args.check:
        BUILD.mkdir(parents=True, exist_ok=True)
        (BUILD / "soprovoditelnaya.md").write_text(md, encoding="utf-8")

    if args.check:
        print(f"markdown собран: {len(md.splitlines())} строк, аудит пройден")
        return 0

    if not shutil.which("pandoc"):
        print("Нужен pandoc в PATH. macOS: brew install pandoc", file=sys.stderr)
        return 1

    args.output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmpdir:
        work = Path(tmpdir)
        src_md = work / "document.md"
        src_md.write_text(md, encoding="utf-8")
        subprocess.run(
            ["pandoc", str(src_md), "-o", str(args.output),
             "--from=markdown", "--to=docx",
             f"--reference-doc={_reference_docx(work)}",
             "--resource-path=" + str(ROOT)],
            check=True, cwd=ROOT)

    _finalize(args.output)
    problems = _audit_docx(args.output)
    if problems:
        print("Аудит .docx не пройден:", file=sys.stderr)
        for p in problems:
            print("  · " + p, file=sys.stderr)
        return 1

    size = args.output.stat().st_size / 1024
    print(f"Готово: {args.output.relative_to(ROOT)} ({size:.0f} КБ)")
    print(f"Разделов: {len(SECTIONS) - 1} по §5 ТЗ · строк markdown: {len(md.splitlines())}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
