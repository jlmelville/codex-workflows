"""Forward existing planning commands to the private project resolver."""

from pathlib import Path
import runpy


if __name__ == "__main__":
    resolver = Path(__file__).resolve().parents[2] / "project-knowledge/scripts/project-path.py"
    runpy.run_path(str(resolver), run_name="__main__")
