# Async Event Test Framework - Syed Ali Zaidi

This is a minimal pytest-based test framework to validate concurrent async event processing against a FastAPI server.

## Features
- 100 concurrent test executions
- Each test creates a new event and waits until it's settled
- Handles single-token-per-user constraint
- Handles token expiration gracefully
- Uses efficient, non-blocking polling

## Setup

### 1. Install dependencies
```bash
python -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

### 2. Start the FastAPI Server
```bash
cd server
./run_server.sh
```

### 3. Run the tests
```bash
cd test_framework
pytest -s test_event_flow.py
```

## Design Notes
- Token management is centralized via `token_manager.py`.
- Only one token is fetched and reused until it expires.
- Token refresh is guarded using an `asyncio.Lock()`.
- Events are submitted and polled using `httpx.AsyncClient()`.
- Status polling occurs every 5 seconds, with a timeout after 3 minutes.

## Assumptions
- Server is running at `http://localhost:8000`
- Username/password: `test` / `test`
- All 100 tests are expected to complete within 3–4 minutes.

## Caveats
- Not suitable for multiprocessing (due to shared token state).