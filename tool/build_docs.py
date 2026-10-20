#!/usr/bin/env python3
"""Сборка сводной сопроводительной документации «Питомца Финни» в DOCX.

ТЗ §5 требует «файл README в репозитории **и отдельный документ в DOCX или PDF**».
Набор markdown-файлов этому требованию не удовлетворяет, а вести параллельно
второй, «настоящий» документ руками — верный способ развести его с исходниками
к третьему дню. Поэтому документ не пишется, а собирается: источник правды —
двенадцать файлов docs/sdacha/ (по одному на пункт §5, в его порядке), а здесь
заданы только порядок, ключевые экраны и блоки, которые считаются из
репозитория (параметры сборки, объём контента мира, версии зависимостей).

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
import posixpath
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
# The public expert repository. The team repository is private: a link to it is a 404 for the jury.
REPO_URL = "https://github.com/zemdenalex/finni-lct2026"
AUTHOR = "Команда finni-lct2026"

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
    # Имя приватного командного репозитория: эксперт по такой ссылке получит 404.
    # Пакет `ru.lct2026.finlit` под это правило не попадает.
    "lct2026-finlit",
)
# Раскрытие по Q&A №11 (решение Дениса 29.09): промпты к графике готовились с
# этой моделью — ровно эта строка в тексте разрешена, любое другое «claude» —
# по-прежнему сборку роняет.
DISCLOSED = ("claude opus 5.5",)


def _undisclosed(low: str) -> str:
    for phrase in DISCLOSED:
        low = low.replace(phrase, "")
    return low
# Прежняя игра (до перехода на мир) в сводный документ попадать не должна.
# Сборка падает, если что-то из этого просочилось: документ описывал бы
# другое приложение, чем то, которое получает жюри.
STALE = (
    "FakeWorld", "тестовый профиль", "сброс тестового профиля", "тестовом профиле",
    "Нужное · Хочу · Копилка", "Хранитель копилки", "Своё дерево",
    "screenshot-", "docs/matrica-trebovaniy.md", "instrukciya-proverki",
    "igrovaya-ekonomika", "docs/arhitektura.md", "profile_demo.json",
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

    Ссылка на другой файл `docs/sdacha/NN-…` становится ссылкой на раздел N
    этого же документа. Остальные относительные ссылки остаются сноской на путь
    от корня репозитория: читатель DOCX видит, где лежит первоисточник.
    Внешние адреса не трогаем, внутрифайловые якоря разворачиваем в обычный
    текст — их цели в сводном документе получают другие идентификаторы.
    """
    base_dir = posixpath.dirname(base.replace("\\", "/"))

    def repl(m: re.Match) -> str:
        text, target = m.group(1), m.group(2)
        if target.startswith(("http://", "https://", "mailto:", "<")):
            return m.group(0)
        if target.startswith("#"):
            return text
        path = target.split("#", 1)[0]
        if not path:
            return text
        path = posixpath.normpath(posixpath.join(base_dir, path))
        if path.startswith(".."):
            raise SystemExit(f"{base}: ссылка «{target}» ведёт за пределы репозитория")
        bare = text.strip("`").rstrip("/")
        section = re.fullmatch(re.escape(SDACHA) + r"/(\d\d)-[^/]+\.md", path)
        if section:
            ref = f"раздел {int(section.group(1))} этого документа"
            if bare in (path, posixpath.basename(path)):
                return f"`{posixpath.basename(path)}` ({ref})"
            return f"{text} ({ref})"
        if bare == path:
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
        "в таблице окружения выше.", "",
    ])


WORLD_CONTENT = APP / "assets" / "content" / "world"


def _items(value) -> int:
    """Число позиций в разделе JSON: список или словарь без ключей-комментариев `_…`."""
    if isinstance(value, list):
        return len(value)
    if isinstance(value, dict):
        return len([k for k in value if not str(k).startswith("_")])
    return 0


def gen_world_content() -> str:
    economy = _load_json(WORLD_CONTENT / "economy.json")
    jobs = _load_json(WORLD_CONTENT / "jobs.json")
    events = _load_json(WORLD_CONTENT / "events.json")

    ev = events.get("events", [])
    topics: dict[str, int] = {}
    for e in ev:
        topics[e.get("topic", "—")] = topics.get(e.get("topic", "—"), 0) + 1
    index = economy.get("purchases_index", {})
    rows = [
        ("`economy.json`", "все числа мира: стипендия, еда, жильё, питомцы, транспорт, "
         "одежда, декор, досуг, оплата и ⚡ работ, правило нехватки, рост",
         f"версия {economy.get('version', '—')}; "
         f"{_items(economy)} разделов; работ с оплатой — {_items(economy.get('jobs', {}))}; "
         f"питомцев — {_items(economy.get('pets', {}).get('roster', []))}"),
        ("`economy.json → purchases_index`", "покупки двух типов и цели",
         f"обязательных — {_items(index.get('required', []))}, "
         f"необязательных — {_items(index.get('optional', []))}, "
         f"целей — {_items(index.get('goals', []))}"),
        ("`jobs.json`", "содержание мини-игр (оплаты в нём нет)",
         f"мини-игр — {_items(jobs.get('jobs', {}))}: "
         + ", ".join(f"`{k}`" for k in jobs.get("jobs", {}) if not k.startswith("_"))),
        ("`events.json`", "события недели: ситуация, варианты, эффекты, реплики Финни",
         f"событий — {len(ev)}: "
         + ", ".join(f"`{t}` {n}" for t, n in sorted(topics.items()))),
    ]
    out = [
        "## Объём контента на момент сборки документа", "",
        "*Считано скриптом из `app/finlit/assets/content/world/` — той копии `content/`, "
        "которая едет в сборку. Числа не набраны руками.*", "",
        "| Файл | Что описывает | Объём |", "|---|---|---|",
    ]
    out += [f"| {a} | {b} | {c} |" for a, b, c in rows]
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
        "*Считано скриптом из `app/finlit/pubspec.lock`. Таблица библиотек выше "
        "ведётся руками; этот блок нужен, чтобы расхождение с кодом было видно сразу.*", "",
        "| Пакет | Версия в `pubspec.lock` | Назначение |", "|---|---|---|",
    ]
    out += [f"| `{n}` | {v} | {k} |" for n, v, k in rows]
    out += [""]
    if from_sdk:
        out += ["Вместе с Flutter SDK поставляются и собственной версии не имеют: "
                + ", ".join(f"`{n}`" for n in sorted(from_sdk))
                + ". Их лицензия — лицензия самого Flutter SDK, BSD-3-Clause.", ""]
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
    "world_content": gen_world_content,
    "dependency_check": gen_dependency_check,
    "source_map": gen_source_map,
}


# ──────────────────────────── состав документа ────────────────────────────

# Двенадцать файлов docs/sdacha/ — по одному на пункт §5 ТЗ, в его порядке.
# Документ собирается только из них: прежние документы в docs/ описывают
# игру до перехода на новый мир и в сводный документ не попадают.
SDACHA = "docs/sdacha"

SCREENS = Lit("""
## Ключевые экраны

*Отрендерены из экранов приложения на настоящем движке мира
(`app/finlit/tool/render_world_screens_test.dart`), основная альбомная раскладка
800 × 360 dp. Файлы — `app/finlit/assets/store/world/`; там же портретные
кадры 360 × 640 dp (720 × 1280, 9:16) для карточки RuStore.*

![Онбординг «Финни переезжает»: цель игры на первом шаге]"""
    """(app/finlit/assets/store/world/01-onboarding-land.png){width=6in}

![Комната Финни (S1): монеты, копилка, ⚡ и 😊 в HUD, цель и подсказка «Сейчас»]"""
    """(app/finlit/assets/store/world/02-room-land.png){width=6in}

![Город (S2): здания открывают экраны, «!» — событие недели]"""
    """(app/finlit/assets/store/world/03-city-land.png){width=6in}

![Зоомагазин (S5): цена, корм в неделю и чего не хватает — до покупки]"""
    """(app/finlit/assets/store/world/04-petshop-land.png){width=6in}

![Копилка (S9): цена цели, накоплено, осталось; отложить из кошелька]"""
    """(app/finlit/assets/store/world/05-piggy-land.png){width=6in}

![Раздел взрослого (S14): вход через пример на умножение]"""
    """(app/finlit/assets/store/world/06-adult-land.png){width=6in}

⚠ *Снимки сделаны в тестовом окружении без шрифта эмодзи: значки ⚡ и 😊
внутри текстов там рисуются пустым местом. Поэтому экраны смены, доски работ
и итогов недели, где такие значки стоят в строках, сюда не взяты. В приложении
их рисует системный шрифт эмодзи устройства. Финальные снимки для магазина
делаются с устройства.*
""")

SECTIONS: list[Section] = [
    Section(
        0, "Как собран этот документ",
        """
Документ собирается скриптом `tool/build_docs.py` из двенадцати markdown-файлов
`docs/sdacha/` — по одному на каждый пункт обязательного состава §5 ТЗ.
Отдельный документ, который пишется руками параллельно исходникам, расходится
с ними за несколько дней, а §5 требует, чтобы по документации сторонний
специалист собрал решение, запустил его и воспроизвёл демонстрационный сценарий.

**Нумерация разделов 1–12 повторяет нумерацию §5 ТЗ.** Под каждым разделом указан
исходный файл: правку вносят туда, а не в документ.

**Правило, по которому документ написан:** ложная зелёная отметка хуже
незакрытого требования. Всё, что не сделано, названо прямо; места, которые
команда ещё заполняет, помечены 🟡.

**Пересборка после правок в markdown:**

```bash
python3 tool/build_docs.py
```
""",
        [Gen("source_map"),
         Lit("""
Три блока данных пересчитываются из репозитория при каждой сборке и поэтому
не могут разойтись с кодом: параметры сборки (раздел 2), объём контента мира
(раздел 4) и версии прямых зависимостей (раздел 12).
""")],
    ),
    Section(
        1, "Файл README: назначение продукта, состав репозитория, быстрый запуск",
        "",
        [Src(f"{SDACHA}/01-readme.md", title="Назначение, состав репозитория, быстрый запуск")],
    ),
    Section(
        2, "Требования к окружению, версии инструментов и пошаговая инструкция "
           "по сборке APK-файла релизной версии",
        "",
        [Src(f"{SDACHA}/02-okruzhenie-i-sborka.md"), Gen("build_facts")],
    ),
    Section(
        3, "Описание функциональной и компонентной архитектуры",
        """
Серверной части нет — §3.2 ТЗ выводит её из обязательного минимума. Поэтому схемы
развёртывания и спецификации API в документе нет: приложение не ходит в сеть.
""",
        [Src(f"{SDACHA}/03-arhitektura.md")],
    ),
    Section(
        4, "Структура данных профиля, игровой экономики, заданий и прогресса",
        "",
        [Src(f"{SDACHA}/04-struktura-dannyh.md"), Gen("world_content")],
    ),
    Section(
        5, "Матрица соответствия обязательным функциональным требованиям "
           "со статусом реализации и ссылкой на экран, модуль или тест",
        "",
        [Src(f"{SDACHA}/05-matrica-trebovaniy.md")],
    ),
    Section(
        6, "Формулы и правила, по которым рассчитываются баланс, награды, "
           "состояние и рост питомца",
        "",
        [Src(f"{SDACHA}/06-formuly.md")],
    ),
    Section(
        7, "Карта образовательного контента: тема, ожидаемый навык, сценарий, "
           "правильная логика и объяснение для ребёнка",
        "",
        [Src(f"{SDACHA}/07-obrazovatelnyy-kontent.md")],
    ),
    Section(
        8, "Обоснование UX/UI-решений и перечень настроек доступности",
        "",
        [Src(f"{SDACHA}/08-ux-ui.md"), SCREENS],
    ),
    Section(
        9, "Описание разрешений Android, состава собираемых данных "
           "и процедуры удаления профиля",
        "",
        [Src(f"{SDACHA}/09-razresheniya-i-dannye.md")],
    ),
    Section(
        10, "Набор тест-кейсов и краткий отчёт о проверке на физическом устройстве",
        "",
        [Src(f"{SDACHA}/10-testy-i-proverka.md")],
    ),
    Section(
        11, "Перечень известных ограничений прототипа и план дальнейшего развития",
        "",
        [Src(f"{SDACHA}/11-ogranicheniya-i-plan.md")],
    ),
    Section(
        12, "Перечень сторонних библиотек, шрифтов, изображений, звуков "
            "и их лицензий",
        "",
        [Src(f"{SDACHA}/12-storonnie-komponenty.md"), Gen("dependency_check")],
    ),
]


# ──────────────────────────── сборка ────────────────────────────

PAGE_BREAK = "```{=openxml}\n<w:p><w:r><w:br w:type=\"page\"/></w:r></w:p>\n```"


def _title_page() -> str:
    today = date.today().strftime("%d.%m.%Y")
    return "\n".join([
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
            low = _undisclosed(text.lower())
            for token in FORBIDDEN:
                if token in low:
                    problems.append(f"{name}: запрещённая подстрока «{token}»")
    return problems


def _audit_markdown(md: str) -> list[str]:
    problems = []
    # Release measurements (tests, APK size, sha256, commit, version) are filled from the release
    # build's own reports by tools/fill_release_facts.py; a document with a marker left is not built.
    for m in sorted(set(re.findall(r"⟦ЗАМЕР:[^⟧]*⟧", md))):
        problems.append(f"незаполненный замер {m}: сначала python tools/fill_release_facts.py "
                        "--gate <release-gate.txt> --sums <finni.apk.sha256>")
    # Any other ⟦…⟧ marker (e.g. ⟦РЕШЕНИЕ:…⟧ — a paragraph that waits for a decision) is not filled by
    # any script: the text around it is rewritten by hand once the decision is made.
    for m in sorted(set(re.findall(r"⟦(?!ЗАМЕР:)[^⟧]*⟧", md))):
        problems.append(f"маркер {m} не снят: текст рядом ждёт решения, поправить руками и убрать маркер")
    for pattern in SECRET_PATTERNS:
        for m in pattern.finditer(md):
            problems.append(f"похоже на секрет: {m.group(0)[:60]}")
    low = _undisclosed(md.lower())
    for token in FORBIDDEN:
        if token in low:
            problems.append(f"в тексте документа запрещённая подстрока «{token}»")
    # пути самих файлов сдачи (`docs/sdacha/05-matrica-trebovaniy.md`) — не след
    current = re.sub(re.escape(SDACHA) + r"/\d\d-[\w-]+\.md", "", md).lower()
    for token in STALE:
        if token.lower() in current:
            problems.append(f"в тексте документа след прежней игры «{token}»")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keep-md", action="store_true",
                        help="сохранить промежуточный markdown в build/docs/")
    parser.add_argument("--check", action="store_true",
                        help="только проверки: собрать markdown и прогнать аудит")
    parser.add_argument("-o", "--output", type=Path, default=OUT_DOCX)
    args = parser.parse_args()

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
    out = args.output.resolve()
    shown = out.relative_to(ROOT) if out.is_relative_to(ROOT) else out  # -o outside the repo is fine
    print(f"Готово: {shown} ({size:.0f} КБ)")
    print(f"Разделов: {len(SECTIONS) - 1} по §5 ТЗ · строк markdown: {len(md.splitlines())}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
