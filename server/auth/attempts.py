import time

from fastapi import HTTPException


class AttemptLimiter:
    """Blocks a key for [window] seconds once it has had [limit] attempts without a success.

    Counts live in memory, so each server process keeps its own.
    """

    def __init__(
        self,
        limit: int = 5,
        window: int = 300,
        clock=time.monotonic,
        detail: str = "Too many attempts. Try again in a few minutes.",
    ):
        self._limit = limit
        self._window = window
        self._clock = clock
        self._detail = detail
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
                detail=self._detail,
                headers={"Retry-After": str(wait)},
            )
        self._attempts[key] = (count + 1, now)

    def harmless(self, key) -> None:
        """Takes back the last attempt, without forgetting the ones before it."""
        count, last = self._attempts.get(key, (0, 0))
        if count > 1:
            self._attempts[key] = (count - 1, last)
        else:
            self.succeeded(key)

    def succeeded(self, key) -> None:
        self._attempts.pop(key, None)
