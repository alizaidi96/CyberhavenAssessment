# FastAPI Async Event Processing Server

A FastAPI-based asynchronous server for testing purposes that handles event processing with JWT authentication and background task processing.

## Features

- **Async FastAPI server** - Handles multiple concurrent requests
- **JWT Authentication** - Secure token-based authentication with 1-minute expiration
- **Background Processing** - Events are processed asynchronously with random delays (1s-3min)
- **Simple Authentication** - Easy-to-use basic auth for token generation
- **In-memory Storage** - Perfect for testing scenarios
- **Comprehensive Testing** - Bash/curl test suite included

## Quick Start

### 1. Install Dependencies

```bash
# Create virtual environment (optional but recommended)
python3 -m venv venv
source venv/bin/activate  # On Windows: venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt
```

### 2. Start the Server

```bash
# Using the provided script (recommended)
./run_server.sh

# Or manually
./venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```

The server will be available at:
- **API:** http://localhost:8000
- **Interactive Docs:** http://localhost:8000/docs
- **ReDoc:** http://localhost:8000/redoc

### 3. Run Tests

```bash
# Run all tests
./test_server.sh

# Run specific tests
./test_server.sh token      # Test token generation only
./test_server.sh workflow   # Test complete workflow
./test_server.sh --help     # See all available options
```

## API Endpoints

### 1. `POST /token`
Get a JWT access token using basic authentication.

**Authentication:** Basic Auth (username: `test`, password: `test`)

**Token Rate Limiting:** Only one active token per user. If a valid token already exists, the server returns the existing token instead of creating a new one. Tokens expire after 1 minute.

**Response:**
```json
{
  "access_token": "eyJ0eXAiOiJKV1QiLCJhbGciOiJIUzI1NiJ9...",
  "token_type": "bearer",
  "expires_in": 60
}
```

**Example:**
```bash
curl -u test:test -X POST http://localhost:8000/token
```

**Note:** If you already have a valid token, the server will return the existing token with the remaining expiration time instead of creating a new one.

### 2. `POST /event`
Submit an event for background processing.

**Authentication:** Bearer Token

**Request Body:**
```json
{
  "data": {
    "key": "value",
    "any": "data structure"
  }
}
```

**Response:** `202 Accepted`
```json
{
  "task_id": "550e8400-e29b-41d4-a716-446655440000"
}
```

**Example:**
```bash
curl -H "Authorization: Bearer <token>" \
     -H "Content-Type: application/json" \
     -d '{"data": {"message": "Hello World"}}' \
     -X POST http://localhost:8000/event
```

### 3. `GET /status/{task_id}`
Check the status and data of a submitted task.

**Authentication:** Bearer Token

**Response:**
```json
{
  "data": {
    "message": "Hello World"
  },
  "status": "pending"  // or "settled"
}
```

**Example:**
```bash
curl -H "Authorization: Bearer <token>" \
     http://localhost:8000/status/550e8400-e29b-41d4-a716-446655440000
```

### 4. `GET /health`
Health check endpoint (no authentication required).

**Response:**
```json
{
  "status": "healthy",
  "timestamp": "2025-01-08T21:23:45.123456"
}
```

## Usage Examples

### Complete Workflow Example

```bash
# 1. Get authentication token
TOKEN=$(curl -s -u test:test -X POST http://localhost:8000/token | \
        python3 -c "import sys, json; print(json.load(sys.stdin)['access_token'])")

# 2. Submit an event
TASK_ID=$(curl -s -H "Authorization: Bearer $TOKEN" \
               -H "Content-Type: application/json" \
               -d '{"data": {"user_id": 123, "action": "login"}}' \
               -X POST http://localhost:8000/event | \
          python3 -c "import sys, json; print(json.load(sys.stdin)['task_id'])")

# 3. Check task status
curl -H "Authorization: Bearer $TOKEN" \
     http://localhost:8000/status/$TASK_ID

# 4. Wait and check again (task should complete within 1-3 minutes)
sleep 10
curl -H "Authorization: Bearer $TOKEN" \
     http://localhost:8000/status/$TASK_ID
```

### Testing Token Expiration

```bash
# Get token
TOKEN=$(curl -s -u test:test -X POST http://localhost:8000/token | \
        python3 -c "import sys, json; print(json.load(sys.stdin)['access_token'])")

# Use token immediately (should work)
curl -H "Authorization: Bearer $TOKEN" \
     -H "Content-Type: application/json" \
     -d '{"data": {"test": "immediate"}}' \
     -X POST http://localhost:8000/event

# Wait for token to expire (61+ seconds)
sleep 65

# Try to use expired token (should fail with 401)
curl -H "Authorization: Bearer $TOKEN" \
     -H "Content-Type: application/json" \
     -d '{"data": {"test": "expired"}}' \
     -X POST http://localhost:8000/event

# Get new token
NEW_TOKEN=$(curl -s -u test:test -X POST http://localhost:8000/token | \
            python3 -c "import sys, json; print(json.load(sys.stdin)['access_token'])")
```

### Processing Delay

Background tasks have a random processing delay between 20 second and 3 minutes (180 seconds). This is configured in the `process_event_task` function:

```python
delay = random.uniform(20, 180)  # 20 second to 3 minutes
```

## Testing

The included test suite (`test_server.sh`) provides comprehensive testing:

### Available Tests

- **Authentication Tests**
  - Valid credentials → should get JWT token
  - Invalid credentials → should get 401
  - Token expiration → should reject expired tokens

- **Event Submission Tests**
  - Valid token + data → should get 202 + task_id
  - No token → should get 401
  - Invalid token → should get 401

- **Status Check Tests**
  - Valid token + existing task → should get task data
  - Valid token + non-existent task → should get 404
  - Invalid token → should get 401

- **Workflow Tests**
  - Complete end-to-end workflow
  - Multiple concurrent requests
  - Task status transitions (pending → settled)

## Architecture

### Async Processing

The server uses FastAPI's `BackgroundTasks` to process events asynchronously:

1. Client submits event to `/event`
2. Server immediately returns 202 with task_id
3. Background task processes the event with random delay
4. Client can check status using `/status/{task_id}`

### Security

- **Basic Authentication**: Simple username/password for `/token` endpoint
- **JWT Tokens**: Secure, time-limited tokens for API access
- **Token Expiration**: 1-minute validity prevents token reuse
- **Plain Text Passwords**: Simplified for testing (not for production)

### Storage

- **In-Memory**: All data stored in Python dictionaries
- **Task Storage**: `{task_id: {"data": {}, "status": "pending|settled"}}`
- **No Persistence**: Data is lost when server restarts (perfect for testing)

## Development

### Project Structure

```
cloudapi/
├── main.py              # FastAPI application
├── requirements.txt     # Python dependencies
├── run_server.sh       # Server startup script
├── test_server.sh      # Test suite
└── README.md          # This documentation
```

## Troubleshooting

### Common Issues

1. **Server not starting**
   ```bash
   # Check if port 8000 is already in use
   lsof -i :8000
   
   # Kill existing process if needed
   kill -9 <PID>
   ```

2. **Tests failing**
   ```bash
   # Ensure server is running
   curl http://localhost:8000/health
   
   # Check server logs for errors
   ```

3. **Token issues**
   ```bash
   # Verify token format
   echo $TOKEN | cut -d. -f2 | base64 -d
   
   # Check token expiration
   python3 -c "
   import jwt
   token = '$TOKEN'
   print(jwt.decode(token, options={'verify_signature': False}))
   "
   ```

## License

This is a testing server created by claude-sonnet-4 for development and testing purposes. Use at your own discretion.
