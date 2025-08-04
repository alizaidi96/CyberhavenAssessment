import httpx
import asyncio
from datetime import datetime, timedelta

_token = None
_expiry = datetime.utcnow()
_lock = asyncio.Lock()

async def get_valid_token(force_refresh=False):
    global _token, _expiry

    async with _lock:
        now = datetime.utcnow()

        if not force_refresh and _token and now < _expiry:
            return _token

        # If token is still valid, use it anyway (even on force_refresh)
        if _token and now < _expiry:
            return _token

        try:
            async with httpx.AsyncClient() as client:
                response = await client.post(
                    "http://localhost:8000/token",
                    auth=("test", "test")
                )
                response.raise_for_status()
                data = response.json()
                _token = data["access_token"]
                _expiry = now + timedelta(seconds=data["expires_in"] - 2)
                return _token
        except httpx.HTTPStatusError as e:
            # If token is rate-limited, and still valid — use cached token
            if e.response.status_code == 429 and _token and now < _expiry:
                return _token
            raise RuntimeError(f"Token request failed: {e.response.status_code} {e.response.text}")