"""Record confirmed handoffs for one local coordinator. Never contact a worker."""

import argparse
import fcntl
import json
import os
import uuid


COMMANDS = """init CHAT...             Create an ordered rotation with unique chat IDs.
status                   Inspect without advancing (default).
claim CHAT               Reserve a chat. Copy attempt into the handoff and request.
sent CHAT TURN ATTEMPT   Bind the turn whose request bears this attempt ID.
cancel CHAT ATTEMPT      Drop this claim only after confirming no dispatch.
finish TURN [FLAGS...]   Confirm release. Flags: check, review, park, incomplete.
park CHAT | ready CHAT   Remove from rotation or restore in original order.
pause | resume           Block or allow new claims. Preserve work in flight.

Use one private local journal per run. IDs are single words. Set --every to
the desired visit intervals for the displayed reminders, including this visit.
Use check for a completed priority check and review for an independent review.
An incomplete turn advances the rotation without counting a completed visit.
Omit ATTEMPT only for an older claim with a null attempt in status.
"""


def require(condition, message):
    if not condition:
        raise ValueError(message)


class Rotation:
    def __init__(self, roster):
        require(roster and len(set(roster)) == len(roster), "expected distinct chats")
        self.order = roster
        self.parked = set()
        self.turns = set()
        self.paused = False
        self.worker = self.turn = self.attempt = None
        self.counts = {key: dict(visits=0, check=0, review=0) for key in roster}

    def eligible(self):
        return next((key for key in self.order if key not in self.parked), None)

    def apply(self, action, *args):
        key = args[0] if args else None
        if action in ("pause", "resume"):
            require(not args, "unexpected arguments")
            self.paused = action == "pause"
        elif action == "finish":
            require(key and key == self.turn, "expected the recorded active turn")
            flags = set(args[1:])
            require(flags <= {"check", "review", "park", "incomplete"}, "unknown finish flag")
            worker = self.worker
            stats = self.counts[worker]
            if "incomplete" not in flags:
                stats["visits"] += 1
            for kind in ("check", "review"):
                if kind in flags:
                    stats[kind] = stats["visits"]
            if "park" in flags:
                self.parked.add(worker)
            following = self.order.index(worker) + 1
            self.order = self.order[following:] + self.order[:following]
            self.worker = self.turn = self.attempt = None
        else:
            require(key in self.counts, "expected a roster chat")
            if action == "claim":
                # Older journals have no label. Never invent one while replaying.
                require(len(args) in (1, 2), "wrong argument count")
                require(not self.paused and not self.worker, "paused or already reserved")
                require(key == self.eligible(), "expected next eligible chat")
                self.worker = key
                self.attempt = args[1] if len(args) == 2 else None
            elif action in ("cancel", "sent"):
                require(key == self.worker and not self.turn, "expected an unbound claim")
                fields = 2 if action == "sent" else 1
                expected = (self.attempt,) if self.attempt else ()
                require(len(args) >= fields and args[fields:] == expected,
                        "expected the active attempt ID (omit only for a legacy claim)")
                if action == "cancel":
                    self.worker = self.attempt = None
                else:
                    require(args[1] not in self.turns, "turn already recorded")
                    self.turn = args[1]
                    self.turns.add(self.turn)
            elif action in ("park", "ready"):
                require(len(args) == 1, "wrong argument count")
                require(key != self.worker, "resolve the active visit first")
                if action == "park":
                    self.parked.add(key)
                else:
                    self.parked.discard(key)
            else:
                raise ValueError("unknown command")

    def summary(self, every):
        target = self.worker or self.eligible()
        result = dict(paused=self.paused, claimed=self.worker, turn=self.turn, attempt=self.attempt,
                      next=None if self.paused or self.worker else target,
                      parked=sorted(self.parked), completed=sum(s["visits"] for s in self.counts.values()))
        if target:
            stats = self.counts[target]
            number = stats["visits"] + 1
            result.update(chat=target, visit=number, last_check=stats["check"],
                          last_review=stats["review"], check_due=number - stats["check"] >= every[0],
                          consider_review=number - stats["review"] >= every[1])
        return result


def journal(path, event):
    require(all(word and not any(c.isspace() for c in word) for word in event),
            "expected nonempty single-word IDs and commands")
    start = event[0] == "init"
    if start:
        rotation = Rotation(event[1:])
    flags = os.O_RDWR | os.O_APPEND
    if start:
        flags |= os.O_CREAT | os.O_EXCL
    with os.fdopen(os.open(path, flags, 0o600), "r+", encoding="utf-8") as log:
        fcntl.flock(log, fcntl.LOCK_EX)
        if not start:
            lines = log.readlines()
            require(lines and lines[-1].endswith("\n"), "incomplete journal, reconcile before continuing")
            head = lines[0].split()
            require(head[:1] == ["init"], "missing roster")
            rotation = Rotation(head[1:])
            for line in lines[1:]:
                require(line.strip(), "empty journal entry")
                rotation.apply(*line.split())
            if event == ["status"]:
                return rotation
            if event[0] == "claim":
                require(len(event) == 2, "expected claim CHAT")
                event = [*event, uuid.uuid4().hex]
            rotation.apply(*event)
        log.write(" ".join(event) + "\n")
        log.flush()
        os.fsync(log.fileno())
    return rotation


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=COMMANDS,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("journal")
    parser.add_argument("event", nargs="*")
    parser.add_argument("--every", nargs=2, type=int, default=(3, 5), metavar=("CHECK", "REVIEW"))
    args = parser.parse_args()
    if min(args.every) < 1:
        parser.error("visit intervals must be positive")
    try:
        rotation = journal(args.journal, args.event or ["status"])
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(json.dumps(rotation.summary(args.every)))


if __name__ == "__main__":
    main()
