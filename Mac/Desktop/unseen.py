"""Private, single-use transfer set. Generate inputs apart from the planner."""
import json
import random
from pathlib import Path
import sys


def generate(seed):
    rng = random.Random(seed)
    names = iter(rng.sample("Ada Quinn Noah Uma Felix June Soren Lena Omar Priya Zoe Luca Ren Petra Ravi Micah Lana Kofi Otto Jules Ann Umair Cody Dean".split(), 24))
    places = iter(rng.sample("Aster Willow Delta Summit Beacon Pine Cypress Copper Juniper Orchard".split(), 10))
    for app in ["TextEdit", "Pages", "Numbers"]:
        for n in range(4):
            a, b = next(names), next(names)
            if app == "TextEdit":
                doc = f"Festival staff\n{a} leads lighting.\n{b} checks tickets.\nDoors open at noon."
                goal, answer = [
                    (f"Replace {a} with Maren and save.", f"replace {a} Maren"),
                    ("Put the word lighting in bold.", "bold lighting"),
                    (f"Use italics for {b}.", f"italic {b}"),
                    ("Make the name of the person who checks tickets bold.", f"bold {b}"),
                ][n]
            elif app == "Pages":
                site = next(places)
                doc = f"Volunteer handbook\n{site} hosts the workshop.\nBring gloves for planting.\n{a} works with {b}."
                goal, answer = [
                    (f"Change the venue from {site} to Granite. Save the handbook.", f"replace {site} Granite"),
                    ("Italicize planting in the handout.", "italic planting"),
                    (f"Give {a} bold type.", f"bold {a}"),
                    ("Emphasize the thing volunteers must bring in bold.", "bold gloves"),
                ][n]
            else:
                site = next(places)
                doc = f"Team\tContact\tRoom\nCoast\t{a}\tCove\nRidge\t{b}\t{site}"
                goal, answer = [
                    (f"Replace {site} with Maplewood.", f"replace {site} Maplewood"),
                    (f"Change the Coast contact from {a} to Mira.", f"replace {a} Mira"),
                    ("Set the Ridge contact to Erin.", f"replace {b} Erin"),
                    ("Move the Coast team to room Hazel.", "replace Cove Hazel"),
                ][n]
            yield {"app": app, "id": f"{app}-{n+1}", "document": doc, "goal": goal, "expected": answer}


if __name__ == "__main__":
    with Path(sys.argv[1]).open("x") as stream:
        json.dump(list(generate(int(sys.argv[2]))), stream, indent=2)
