import time

from fastapi import HTTPException


class AttemptLimiter:
    """Blocks a key for [window] seconds once it has had [limit] attempts without a success.

    Counts live in memory, so each server process keeps its own.
    """

    def __init__(self, limit: int = 5, window: int = 300, clock=time.monotonic):
        self._limit = limit
        self._window = window
        self._clock = clock
        self._attempts: dict = {}  # key -> (count, time of the last one)

    def __len__(self) -> int:
        return len(self._attempts)

    def attempt(self, key) -> None:
        """Counts an attempt before its outcome is known, so parallel guesses can't slip through."""
        now = self._clock()
        self._attempts = {
            k: v for k, v in self._attempts.items() if now - v[1] < self._window
        }
        count, last = self._attempts.get(key, (0, now))
        if count >= self._limit:
            wait = max(1, round(self._window - (now - last)))
            raise HTTPException(
                status_code=429,
                detail="Too many attempts. Try again in a few minutes.",
                headers={"Retry-After": str(wait)},
            )
        self._attempts[key] = (count + 1, now)

    def succeeded(self, key) -> None:
        self._attempts.pop(key, None)
