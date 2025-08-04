import pytest
import asyncio
import httpx
from token_manager import get_valid_token

BASE_URL = "http://localhost:8000"

@pytest.mark.asyncio
async def test_100_concurrent_events():
    token = await get_valid_token()
    tasks = [run_single_event_test(i, token) for i in range(100)]
    results = await asyncio.gather(*tasks, return_exceptions=True)

    failures = 0
    for i, result in enumerate(results):
        if isinstance(result, Exception):
            print(f"Test {i} failed: {result}")
            failures += 1
        else:
            print(f"Test {i} passed.")

    assert failures <= 2, f"{failures} test(s) failed out of 100 — threshold exceeded."

async def run_single_event_test(index, token):
    headers = {"Authorization": f"Bearer {token}"}
    async with httpx.AsyncClient() as client:
        try:
            response = await client.post(
                f"{BASE_URL}/event",
                json={"data": {"test_id": index}},
                headers=headers
            )
            response.raise_for_status()
        except httpx.HTTPStatusError as e:
            raise RuntimeError(f"[{index}] Failed to submit event: {e.response.status_code} {e.response.text}")

        task_id = response.json()["task_id"]

        for attempt in range(48):  # up to 4 minutes
            print(f"[{index}] Checking status of task {task_id}, attempt {attempt + 1}/48")
            await asyncio.sleep(5)
            try:
                resp = await client.get(f"{BASE_URL}/status/{task_id}", headers=headers)
                if resp.status_code == 401:
                    return await retry_with_fresh_token(index, task_id)

                resp.raise_for_status()
                if resp.json()["status"] == "settled":
                    return "settled"
            except httpx.HTTPError:
                continue

    raise TimeoutError(f"[{index}] Event {task_id} did not settle in time")

async def retry_with_fresh_token(index, task_id):
    token = await get_valid_token(force_refresh=True)
    headers = {"Authorization": f"Bearer {token}"}
    async with httpx.AsyncClient() as client:
        for attempt in range(48):  # retry for 4 more minutes
            print(f"[{index}] (retry) Checking status of task {task_id}, attempt {attempt + 1}/48")
            await asyncio.sleep(5)
            try:
                resp = await client.get(f"{BASE_URL}/status/{task_id}", headers=headers)

                if resp.status_code == 401:
                    # This means even the new token failed — likely rate-limited again
                    print(f"[{index}] Warning: retry token also rejected. Retrying with shared token...")
                    token = await get_valid_token(force_refresh=False)
                    headers = {"Authorization": f"Bearer {token}"}
                    continue

                resp.raise_for_status()
                if resp.json()["status"] == "settled":
                    return "settled"
            except httpx.HTTPError:
                continue

    raise TimeoutError(f"[{index}] (retry) Event {task_id} did not settle in time")