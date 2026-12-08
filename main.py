"""Interactive terminal interface for the scam message detector."""

from itertools import cycle
import os
import sys
from threading import Event, Thread

from backend import PredictionError, predict

# GNU Readline keeps a bracketed multiline paste together as one input.
try:
    import readline
except ImportError:
    pass
else:
    backend = getattr(readline, "backend", readline.__doc__ or "")
    if "libedit" not in backend.lower():
        readline.parse_and_bind("set enable-bracketed-paste on")


def main() -> None:
    interactive = sys.stdout.isatty() and os.environ.get("TERM") != "dumb"
    colour = interactive and "NO_COLOR" not in os.environ

    def paint(text: str, code: str) -> str:
        return f"\033[{code}m{text}\033[0m" if colour else text

    def spin(stop: Event) -> None:
        for frame in cycle("|/-\\"):
            print(f"\rAnalysing message... {frame}", end="", flush=True)
            if stop.wait(0.1):
                return

    print(paint("================================\n"
                "     SCAM MESSAGE DETECTOR\n"
                "================================", "1;36"))

    while True:
        try:
            message = input("\nEnter message: ").strip()
        except (EOFError, KeyboardInterrupt):
            print()
            return
        if message.lower() == "exit":
            return
        if not message:
            continue

        print()
        stop = Event()
        spinner = Thread(target=spin, args=(stop,)) if interactive else None
        if spinner:
            spinner.start()
        else:
            print("Analysing message...", flush=True)

        try:
            classification, confidence = predict(message)
        except PredictionError as error:
            result = paint(str(error), "33")
        except KeyboardInterrupt:
            result = "Analysis cancelled."
        else:
            code = "1;31" if classification == "SCAM" else "1;32"
            width = 20
            filled = round(confidence / 100 * width)
            bar = "#" * filled + "-" * (width - filled)
            result = (
                f"Prediction: {paint(classification, code)}\n"
                f"Confidence: {confidence:.1f}%  {paint(f'[{bar}]', code)}"
            )
        finally:
            if spinner:
                stop.set()
                spinner.join()
                print("\r\033[2KAnalysing message...")

        print(f"\n{result}")


if __name__ == "__main__":
    main()
