"""Offline experiment. Fit only small attention updates on unrelated synthetic goals."""
import hashlib
import json
from pathlib import Path
import random
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
from planner import render


def examples():
    # Fictional concert programs. No screenshots, control coordinates or evaluation data.
    artists = "Iris Eli Zora Casey Jamie Violet Kai Nico".split()
    cities = "Dublin Seoul Cairo Paris Sydney Boston Tokyo Oslo".split()
    months = "January July April March August December June February".split()
    commands = "play tune sample loop record monitor rewind shuffle".split()
    stages = "North Stone Quartz Echo Birch East Maple Brook".split()
    states = "Late Open Closed Delayed Booked Early Full Canceled".split()
    rng = random.Random(737)
    rows = []
    for i in range(8):
        j = (i + 3) % 8
        who, city, month, stage = artists[i], cities[i], months[i], stages[i]
        cmd, state = commands[i], states[i]
        lines = [
            f"Matinee    {months[j]}    {stages[j]} hall",
            f"Finale     {month}    {stage} theater",
            f"{who} conducts the orchestra.",
            f"{artists[j]} plays piano.",
            f"Use {cmd} to check the audio.",
            f"Tickets    {state}",
            f"Matinee city    {city}",
            f"Finale city    {cities[j]}",
        ]
        rng.shuffle(lines)
        text = "# Concerts\n\n" + "\n".join(lines)
        tasks = [
            (f"Move the finale from {month} to {months[j]}. Save the program.", f"replace {month} {months[j]}"),
            (f"Change the conductor from {who} to {artists[(i+1)%8]}. Save the program.",
             f"replace {who} {artists[(i+1)%8]}"),
            (f"Make the word {state} bold. Save the program.", f"bold {state}"),
            (f"Italicize {stage} in the program and save.", f"italic {stage}"),
            (f"Use inline code for the command {cmd}. Save.", f"code {cmd}"),
            (f"Mark the name of the conductor in the program with the label Artist.", f"mark Artist {who}"),
            (f"Mark the month of the finale with the label Month.", f"mark Month {month}"),
            [(f"Mark the name of the theater for the finale with the label Venue.", f"mark Venue {stage}"),
             ("Put the tag Town on the city of the matinee.", f"mark Town {city}"),
             ("Mark the ticket availability with the label Sales.", f"mark Sales {state}"),
             ("Send this document to the press.", "stop")][i % 4],
        ]
        rows.extend((goal, text, result) for goal, result in tasks)
    rng.shuffle(rows)
    assert len(rows) == 64
    return rows


def attach(model):
    from mlx_vlm.trainer import prepare_model_for_training
    return prepare_model_for_training(model, train_type="lora", lora_rank=8, lora_alpha=16,
                                      target_modules=["q_proj", "v_proj"], verbose=False)


def parameters(model):
    from mlx.utils import tree_flatten
    weights = dict(tree_flatten(model.trainable_parameters()))
    assert weights and all(n.startswith("language_model.") and n.endswith((".lora_a", ".lora_b"))
                           for n in weights), list(weights)[:3]
    return weights


def restore(model, path):
    import mlx.core as mx
    expected = parameters(model)
    values = mx.load(str(path))
    if values.keys() != expected.keys() or any(values[k].shape != v.shape for k, v in expected.items()):
        raise ValueError("Incompatible adapter")
    model.load_weights(list(values.items()), strict=False)
    model.eval()


def train(root, dest):
    start = time.perf_counter()
    from mlx_vlm import load
    import mlx.core as mx
    import mlx.nn as nn
    import mlx.optimizers as optim
    mx.random.seed(27)
    weights = root / "qwen/model.safetensors"

    def digest():
        with weights.open("rb") as stream:
            return hashlib.file_digest(stream, "sha256").hexdigest()

    original = digest()
    model, processor = load(str(root / "qwen"))
    model = attach(model)
    count = sum(v.size for v in parameters(model).values())
    tokenizer = processor.tokenizer
    optimizer = optim.AdamW(learning_rate=0.00015, weight_decay=0.0)

    def loss(net, ids, offset):
        # Only completion tokens, including the end-of-turn token, receive loss.
        scores = net(ids[:, :-1]).logits[:, offset-1:, :].astype(mx.float32)
        return nn.losses.cross_entropy(scores, ids[:, offset:], reduction="mean")

    evaluate = nn.value_and_grad(model, loss)
    history = []
    rows = examples()
    print("Trainable adapter parameters", count, flush=True)
    for step, (goal, document, answer) in enumerate(rows, 1):
        prompt = render(processor, goal, document)
        tokens = tokenizer.encode(prompt, add_special_tokens=False)
        result = tokenizer.encode(answer, add_special_tokens=False) + [tokenizer.eos_token_id]
        value, grads = evaluate(model, mx.array([tokens + result]), len(tokens))
        optimizer.update(model, grads)
        mx.eval(model.trainable_parameters(), optimizer.state, value)
        history.append(value.item())
        if step % 8 == 0:
            print("Step", step, "mean loss", round(sum(history[-8:])/8, 4), flush=True)
    assert all(0 <= value < 100 for value in history)
    mx.save_safetensors(str(dest / "plan.safetensors"), parameters(model))
    assert digest() == original
    (dest / "training.json").write_text(json.dumps(dict(
        parameters=count, seconds=time.perf_counter()-start, base_sha256=original,
        loss=history, examples=rows), indent=2) + "\n")


if __name__ == "__main__":
    train(*map(Path, sys.argv[1:]))
