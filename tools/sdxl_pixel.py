"""
sdxl_pixel.py — generate pixel-art PNGs locally via a local ComfyUI server
(SDXL base 1.0 + nerijs/pixel-art-xl LoRA), no external API, no keys.

Where things live (Windows, this machine):
  ComfyUI portable : C:\\Users\\zd\\AppData\\Local\\claude-tools\\comfyui\\ComfyUI_windows_portable\\
  Checkpoint       : ...\\ComfyUI\\models\\checkpoints\\sd_xl_base_1.0.safetensors
  LoRA             : ...\\ComfyUI\\models\\loras\\pixel-art-xl.safetensors
  Server           : python_embeded\\python.exe -s ComfyUI\\main.py --listen 127.0.0.1 --port 8188

Usage:
  # Server already running on 127.0.0.1:8188:
  python sdxl_pixel.py --prompt "pixel art, isometric small pet shop building" \\
      --out "assets/gen-test/sdxl/test-petshop.png"

  # Let the script start ComfyUI itself, wait for it, generate, and leave it running:
  python sdxl_pixel.py --start --prompt "pixel art, a cute corgi" --out out.png

Flags:
  --prompt TEXT          positive prompt (script prepends nothing; put "pixel art" in it yourself)
  --negative TEXT        negative prompt (default: "3d render, realistic, blurry, jpeg artifacts,
                          watermark, text, low quality" — the LoRA card recommends at least
                          "3d render, realistic")
  --seed INT             default: random
  --steps INT            default: 30
  --cfg FLOAT            default: 7.0 (plain SDXL, not the LCM-LoRA 8-step/1.5-cfg combo)
  --size WxH             default: 1024x1024
  --lora-strength FLOAT  default: 0.9 (LoRA card recommends 1.2 only for the LCM-LoRA combo)
  --out PATH             where to save the PNG
  --init PNG             img2img: paint over this image (code-drawn geometry keeps the shape)
  --denoise FLOAT        img2img strength, default 0.5 (0.3 keeps the shape, 0.7 repaints)
  --start                start ComfyUI (python_embeded) if the server isn't already answering,
                          wait for /system_stats, then generate
  --host / --port        default 127.0.0.1 / 8188
  --checkpoint / --lora  override the model filenames (as ComfyUI's /object_info sees them)

Only the Python standard library is used (urllib, json, socket, subprocess, time).
The HTTP opener explicitly bypasses any configured proxy, since 127.0.0.1 must
never go through a SOCKS/system proxy.
"""

import argparse
import json
import os
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid

COMFY_ROOT = r"C:\Users\zd\AppData\Local\claude-tools\comfyui\ComfyUI_windows_portable"
PYTHON_EMBEDED = os.path.join(COMFY_ROOT, "python_embeded", "python.exe")
MAIN_PY = os.path.join(COMFY_ROOT, "ComfyUI", "main.py")

DEFAULT_NEGATIVE = (
    "3d render, realistic, blurry, jpeg artifacts, watermark, text, low quality"
)

# Bypass any system/SOCKS proxy for localhost calls — Windows urllib can otherwise
# route 127.0.0.1 through a configured proxy, which silently hangs or fails.
_OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def http_json(url, data=None, method="GET", timeout=30):
    body = None
    headers = {}
    if data is not None:
        body = json.dumps(data).encode("utf-8")
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=body, headers=headers, method=method)
    with _OPENER.open(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def server_is_up(host, port, timeout=1.5):
    try:
        http_json(f"http://{host}:{port}/system_stats", timeout=timeout)
        return True
    except Exception:
        return False


def start_server(host, port, log_path):
    if not os.path.isfile(PYTHON_EMBEDED):
        sys.exit(f"BLOCKED: embedded python not found at {PYTHON_EMBEDED}")
    if not os.path.isfile(MAIN_PY):
        sys.exit(f"BLOCKED: ComfyUI main.py not found at {MAIN_PY}")
    log_f = open(log_path, "w", encoding="utf-8", errors="replace")
    subprocess.Popen(
        [PYTHON_EMBEDED, "-s", MAIN_PY, "--listen", host, "--port", str(port)],
        cwd=os.path.join(COMFY_ROOT, "ComfyUI"),
        stdout=log_f,
        stderr=subprocess.STDOUT,
    )
    print(f"Starting ComfyUI, log: {log_path}")
    deadline = time.time() + 180
    while time.time() < deadline:
        if server_is_up(host, port):
            print("ComfyUI is up.")
            return
        time.sleep(2)
    sys.exit(f"BLOCKED: ComfyUI did not become ready within 180s. See {log_path}")


def build_workflow(prompt, negative, seed, steps, cfg, width, height,
                    checkpoint, lora, lora_strength):
    return {
        "3": {
            "class_type": "KSampler",
            "inputs": {
                "seed": seed,
                "steps": steps,
                "cfg": cfg,
                "sampler_name": "euler",
                "scheduler": "normal",
                "denoise": 1.0,
                "model": ["10", 0],
                "positive": ["6", 0],
                "negative": ["7", 0],
                "latent_image": ["5", 0],
            },
        },
        "4": {
            "class_type": "CheckpointLoaderSimple",
            "inputs": {"ckpt_name": checkpoint},
        },
        "5": {
            "class_type": "EmptyLatentImage",
            "inputs": {"width": width, "height": height, "batch_size": 1},
        },
        "6": {
            "class_type": "CLIPTextEncode",
            "inputs": {"text": prompt, "clip": ["10", 1]},
        },
        "7": {
            "class_type": "CLIPTextEncode",
            "inputs": {"text": negative, "clip": ["10", 1]},
        },
        "8": {
            "class_type": "VAEDecode",
            "inputs": {"samples": ["3", 0], "vae": ["4", 2]},
        },
        "9": {
            "class_type": "SaveImage",
            "inputs": {"filename_prefix": "sdxl_pixel", "images": ["8", 0]},
        },
        "10": {
            "class_type": "LoraLoader",
            "inputs": {
                "lora_name": lora,
                "strength_model": lora_strength,
                "strength_clip": lora_strength,
                "model": ["4", 0],
                "clip": ["4", 1],
            },
        },
    }


def upload_image(host, port, path):
    """POST /upload/image (multipart) and return the name ComfyUI stored it under."""
    boundary = uuid.uuid4().hex
    name = os.path.basename(path)
    with open(path, "rb") as f:
        data = f.read()
    crlf = chr(13) + chr(10)
    head = (f"--{boundary}{crlf}Content-Disposition: form-data; name=\"image\"; filename=\"{name}\"{crlf}"
            f"Content-Type: image/png{crlf}{crlf}")
    tail = (f"{crlf}--{boundary}{crlf}Content-Disposition: form-data; name=\"overwrite\"{crlf}{crlf}true"
            f"{crlf}--{boundary}--{crlf}")
    body = head.encode() + data + tail.encode()
    req = urllib.request.Request(f"http://{host}:{port}/upload/image", data=body, method="POST",
                                 headers={"Content-Type": f"multipart/form-data; boundary={boundary}"})
    with _OPENER.open(req, timeout=60) as resp:
        return json.loads(resp.read().decode("utf-8"))["name"]


def make_img2img(workflow, image_name, denoise):
    """Start from an init image instead of noise: our code-drawn geometry, painted over by SDXL."""
    workflow["11"] = {"class_type": "LoadImage", "inputs": {"image": image_name}}
    workflow["12"] = {"class_type": "VAEEncode", "inputs": {"pixels": ["11", 0], "vae": ["4", 2]}}
    workflow["3"]["inputs"]["latent_image"] = ["12", 0]
    workflow["3"]["inputs"]["denoise"] = denoise
    del workflow["5"]
    return workflow


def queue_prompt(host, port, workflow, client_id):
    return http_json(
        f"http://{host}:{port}/prompt",
        data={"prompt": workflow, "client_id": client_id},
        method="POST",
    )


def wait_for_result(host, port, prompt_id, timeout=600):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            hist = http_json(f"http://{host}:{port}/history/{prompt_id}", timeout=10)
        except Exception:
            hist = {}
        if prompt_id in hist:
            entry = hist[prompt_id]
            status = entry.get("status", {})
            if status.get("completed") is True or "outputs" in entry:
                outputs = entry.get("outputs", {})
                for node_out in outputs.values():
                    for img in node_out.get("images", []):
                        return img
            if status.get("status_str") == "error":
                raise RuntimeError(f"ComfyUI reported error: {status}")
        time.sleep(1)
    raise TimeoutError(f"Timed out waiting for prompt {prompt_id} after {timeout}s")


def download_image(host, port, img, out_path):
    from urllib.parse import urlencode

    qs = urlencode(
        {
            "filename": img["filename"],
            "subfolder": img.get("subfolder", ""),
            "type": img.get("type", "output"),
        }
    )
    url = f"http://{host}:{port}/view?{qs}"
    req = urllib.request.Request(url)
    try:
        with _OPENER.open(req, timeout=60) as resp:
            data = resp.read()
    except OSError:
        # ComfyUI 0.37 sometimes never answers /view (29.09 night): read the file from its output folder.
        local = os.path.join(COMFY_ROOT, "ComfyUI", img.get("type", "output"), img.get("subfolder", ""),
                             img["filename"])
        with open(local, "rb") as f:
            data = f.read()
    os.makedirs(os.path.dirname(os.path.abspath(out_path)) or ".", exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(data)


def check_models_present(host, port, checkpoint, lora):
    try:
        ckpts = http_json(f"http://{host}:{port}/object_info/CheckpointLoaderSimple")
        ckpt_list = ckpts["CheckpointLoaderSimple"]["input"]["required"]["ckpt_name"][0]
        loras = http_json(f"http://{host}:{port}/object_info/LoraLoader")
        lora_list = loras["LoraLoader"]["input"]["required"]["lora_name"][0]
    except Exception as e:
        print(f"WARNING: could not verify model lists via /object_info: {e}")
        return
    if checkpoint not in ckpt_list:
        sys.exit(f"BLOCKED: checkpoint '{checkpoint}' not seen by ComfyUI. Available: {ckpt_list}")
    if lora not in lora_list:
        sys.exit(f"BLOCKED: lora '{lora}' not seen by ComfyUI. Available: {lora_list}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--prompt", required=True)
    ap.add_argument("--negative", default=DEFAULT_NEGATIVE)
    ap.add_argument("--seed", type=int, default=None)
    ap.add_argument("--steps", type=int, default=30)
    ap.add_argument("--cfg", type=float, default=7.0)
    ap.add_argument("--size", default="1024x1024")
    ap.add_argument("--lora-strength", type=float, default=0.9)
    ap.add_argument("--out", required=True)
    ap.add_argument("--start", action="store_true", help="start ComfyUI if not already running")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=8188)
    ap.add_argument("--checkpoint", default="sd_xl_base_1.0.safetensors")
    ap.add_argument("--lora", default="pixel-art-xl.safetensors")
    ap.add_argument("--timeout", type=int, default=600)
    ap.add_argument("--init", help="img2img: start from this PNG (e.g. code-drawn geometry)")
    ap.add_argument("--denoise", type=float, default=0.5, help="img2img strength: 0.3 keeps shape, 0.7 repaints")
    args = ap.parse_args()

    width, height = (int(x) for x in args.size.lower().split("x"))
    seed = args.seed if args.seed is not None else int.from_bytes(os.urandom(4), "big")

    if not server_is_up(args.host, args.port):
        if not args.start:
            sys.exit(
                f"BLOCKED: ComfyUI not reachable at {args.host}:{args.port}. "
                f"Pass --start to launch it, or start it yourself first."
            )
        start_server(args.host, args.port, log_path=os.path.join(
            os.path.dirname(os.path.abspath(args.out)) or ".", "comfyui_server.log"))

    check_models_present(args.host, args.port, args.checkpoint, args.lora)

    workflow = build_workflow(
        prompt=args.prompt,
        negative=args.negative,
        seed=seed,
        steps=args.steps,
        cfg=args.cfg,
        width=width,
        height=height,
        checkpoint=args.checkpoint,
        lora=args.lora,
        lora_strength=args.lora_strength,
    )

    if args.init:
        workflow = make_img2img(workflow, upload_image(args.host, args.port, args.init), args.denoise)

    client_id = str(uuid.uuid4())
    t0 = time.time()
    try:
        resp = queue_prompt(args.host, args.port, workflow, client_id)
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        sys.exit(f"BLOCKED: /prompt rejected the workflow ({e.code}):\n{body}")
    prompt_id = resp["prompt_id"]
    print(f"Queued prompt_id={prompt_id} seed={seed} steps={args.steps} cfg={args.cfg} "
          f"size={width}x{height} lora_strength={args.lora_strength}")

    img = wait_for_result(args.host, args.port, prompt_id, timeout=args.timeout)
    elapsed = time.time() - t0
    download_image(args.host, args.port, img, args.out)
    print(f"Saved: {args.out}")
    print(f"Elapsed (queue -> saved): {elapsed:.1f}s")


if __name__ == "__main__":
    main()
