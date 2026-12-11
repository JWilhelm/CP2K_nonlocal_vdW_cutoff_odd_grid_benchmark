"""Table of all crystal test cases: current CP2K master vs this pull request (4 MPI ranks)."""
import os, re
def result(path):
    if not os.path.exists(path):
        return "not run"
    text = open(path).read()
    if "G vector not found" in text:
        return "stops: G vector not found"
    if "SCF run NOT converged" in text:
        return "stops: SCF run NOT converged"
    e = re.findall(r"ENERGY\| Total FORCE_EVAL.*?(-?\d+\.\d+)", text)
    return e[-1] if e and "PROGRAM ENDED" in text else "incomplete"
rows = ["| input | current CP2K master | this PR |", "|---|---|---|"]
for case in sorted(os.listdir("crystals/master")):
    rows.append(f"| {case} | {result(f'crystals/master/{case}/sp.out')} | {result(f'crystals/cutoff/{case}/sp.out')} |")
open("table_crystals.md", "w").write("\n".join(rows) + "\n")
