# created by claude-sonnet-4
import asyncio
import random
import uuid
from datetime import datetime, timedelta
from typing import Dict, Any, Optional

from fastapi import FastAPI, HTTPException, Depends, BackgroundTasks, status
from fastapi.security import HTTPBasic, HTTPBasicCredentials, HTTPBearer, HTTPAuthorizationCredentials
from jose import JWTError, jwt
from pydantic import BaseModel

# Configuration
SECRET_KEY = "your-secret-key-for-jwt-signing-change-in-production"
ALGORITHM = "HS256"
ACCESS_TOKEN_EXPIRE_MINUTES = 1

# Test credentials
TEST_USERNAME = "test"
TEST_PASSWORD = "test"

# In-memory storage
tasks_storage: Dict[str, Dict[str, Any]] = {}
active_tokens: Dict[str, Dict[str, Any]] = {}  # {username: {"token": str, "expires_at": datetime}}

# FastAPI app
app = FastAPI(title="Async Event Processing API", version="1.0.0")

# Security schemes
security_basic = HTTPBasic()
security_bearer = HTTPBearer()

# Pydantic models
class EventData(BaseModel):
    data: Dict[str, Any]

class TokenResponse(BaseModel):
    access_token: str
    token_type: str
    expires_in: int

class EventResponse(BaseModel):
    task_id: str

class StatusResponse(BaseModel):
    data: Dict[str, Any]
    status: str

# Token management functions
def is_token_expired(expires_at: datetime) -> bool:
    """Check if a token has expired"""
    return datetime.utcnow() >= expires_at

def has_valid_active_token(username: str) -> bool:
    """Check if user has a valid active token"""
    if username not in active_tokens:
        return False
    
    token_info = active_tokens[username]
    if is_token_expired(token_info["expires_at"]):
        # Clean up expired token
        del active_tokens[username]
        return False
    
    return True

def store_active_token(username: str, token: str, expires_at: datetime):
    """Store active token for user"""
    active_tokens[username] = {
        "token": token,
        "expires_at": expires_at
    }

# Authentication functions
def verify_basic_credentials(credentials: HTTPBasicCredentials = Depends(security_basic)):
    """Verify basic authentication credentials"""
    if credentials.username != TEST_USERNAME or credentials.password != TEST_PASSWORD:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid credentials",
            headers={"WWW-Authenticate": "Basic"},
        )
    return credentials.username

def create_access_token(data: dict, expires_delta: Optional[timedelta] = None):
    """Create JWT access token"""
    to_encode = data.copy()
    if expires_delta:
        expire = datetime.utcnow() + expires_delta
    else:
        expire = datetime.utcnow() + timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    
    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    return encoded_jwt

def verify_token(credentials: HTTPAuthorizationCredentials = Depends(security_bearer)):
    """Verify JWT token"""
    try:
        payload = jwt.decode(credentials.credentials, SECRET_KEY, algorithms=[ALGORITHM])
        username: str = payload.get("sub")
        if username is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid token",
                headers={"WWW-Authenticate": "Bearer"},
            )
        return username
    except JWTError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid token",
            headers={"WWW-Authenticate": "Bearer"},
        )

# Background task processing
async def process_event_task(task_id: str, event_data: Dict[str, Any]):
    """Process event in background with random delay"""
    # Random delay between 2 second and 3 minutes (180 seconds)
    delay = random.uniform(20, 180)
    await asyncio.sleep(delay)
    
    # Update task status to settled
    if task_id in tasks_storage:
        tasks_storage[task_id]["status"] = "settled"

# API Endpoints
@app.post("/token", response_model=TokenResponse)
async def get_access_token(username: str = Depends(verify_basic_credentials)):
    """Get JWT access token using basic authentication - limited to one active token per user"""
    
    # Check if user already has a valid active token
    if has_valid_active_token(username):
        token_info = active_tokens[username]
        remaining_time = int((token_info["expires_at"] - datetime.utcnow()).total_seconds())
        
        # Only rate limit if there's actually time remaining
        if remaining_time > 0:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail=f"Rate limit exceeded. You already have a valid token. Please wait {remaining_time} seconds before requesting a new token.",
                headers={
                    "Retry-After": str(remaining_time),
                    "X-RateLimit-Reset": token_info["expires_at"].isoformat(),
                    "X-RateLimit-Remaining": "0"
                }
            )
    
    # Create new token
    access_token_expires = timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    expires_at = datetime.utcnow() + access_token_expires
    access_token = create_access_token(
        data={"sub": username}, expires_delta=access_token_expires
    )
    
    # Store the active token
    store_active_token(username, access_token, expires_at)
    
    return TokenResponse(
        access_token=access_token,
        token_type="bearer",
        expires_in=ACCESS_TOKEN_EXPIRE_MINUTES * 60
    )

@app.post("/event", status_code=status.HTTP_202_ACCEPTED, response_model=EventResponse)
async def submit_event(
    event: EventData,
    background_tasks: BackgroundTasks,
    username: str = Depends(verify_token)
):
    """Submit event for processing"""
    task_id = str(uuid.uuid4())
    
    # Store task with initial status
    tasks_storage[task_id] = {
        "data": event.data,
        "status": "pending",
        "created_at": datetime.utcnow().isoformat()
    }
    
    # Start background processing
    background_tasks.add_task(process_event_task, task_id, event.data)
    
    return EventResponse(task_id=task_id)

@app.get("/status/{task_id}", response_model=StatusResponse)
async def get_task_status(task_id: str, username: str = Depends(verify_token)):
    """Get task status and data"""
    if task_id not in tasks_storage:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Task not found"
        )
    
    task = tasks_storage[task_id]
    return StatusResponse(
        data=task["data"],
        status=task["status"]
    )

# Health check endpoint (no auth required)
@app.get("/health")
async def health_check():
    """Health check endpoint"""
    return {"status": "healthy", "timestamp": datetime.utcnow().isoformat()}

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
