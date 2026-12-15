"""One offline MLX worker. Standard input carries a screenshot and a request per line."""
import base64
import io
import json
import re
import sys
import time
from pathlib import Path


def point(key, answer, width, height):
    answer = answer.strip()
    if answer.startswith("<|box_start|>") and answer.endswith("<|box_end|>"):
        answer = answer.removeprefix("<|box_start|>").removesuffix("<|box_end|>")
    match = re.fullmatch(r"\s*\((\d{1,4}),\s*(\d{1,4})\)\s*", answer)
    if not match:
        return None
    x, y = map(int, match.groups())
    if key == "qwen":
        if x > 1000 or y > 1000:
            return None
        x, y = min(width - 1, x * width // 1000), min(height - 1, y * height // 1000)
    return [x, y] if x < width and y < height else None


def reply(obj):
    print("RESULT " + json.dumps(obj), flush=True)


def serve(key, root):
    start = time.perf_counter()
    from mlx_vlm import load, generate
    from PIL import Image
    import mlx.core as mx
    mx.random.seed(0)
    model, processor = load(str(root / key))
    mx.synchronize()
    reply({"load": time.perf_counter() - start})
    for line in sys.stdin:
        request = json.loads(line)
        frame = Image.open(io.BytesIO(base64.b64decode(request["image"]))).convert("RGB")
        width, height = frame.size
        units = ("Use coordinates normalized to 0 through 1000 on each axis."
                 if key == "qwen" else f"Use pixels. Image height {height}, width {width}.")
        instruction = ("Locate the requested element in this screenshot. " + units
                       + " Return only its center in the format (x,y).")
        messages = [
            {"role": "system", "content": instruction},
            {"role": "user", "content": [{"type": "image"}, {"type": "text", "text": request["target"]}]}
        ]
        prompt = processor.apply_chat_template(messages, tokenize=False, add_generation_prompt=True)
        before = time.perf_counter()
        result = generate(model, processor, prompt, image=[frame], max_tokens=32,
                          temperature=0.0, verbose=False)
        mx.synchronize()
        reply({"answer": result.text, "point": point(key, result.text, width, height),
               "generation": time.perf_counter() - before, "tokens": result.generation_tokens})


if __name__ == "__main__":
    serve(sys.argv[1], Path(sys.argv[2]))
