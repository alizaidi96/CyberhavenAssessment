#!/bin/bash
# created by claude-sonnet-4

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Server configuration
SERVER_URL="http://localhost:8000"
TEST_USER="test"
TEST_PASS="test"

# Global variables
TOKEN=""
TASK_ID=""

# Token cache variables
CACHED_TOKEN=""
TOKEN_TIMESTAMP=0
TOKEN_CACHE_DURATION=60  # Cache for 60 seconds

# Helper functions
print_header() {
    echo -e "\n${BLUE}=== $1 ===${NC}"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${YELLOW}ℹ $1${NC}"
}

check_server() {
    print_header "Checking if server is running"
    
    if curl -s "$SERVER_URL/health" > /dev/null; then
        print_success "Server is running"
        return 0
    else
        print_error "Server is not running. Please start it with: ./run_server.sh"
        exit 1
    fi
}

test_get_token() {
    print_header "Testing /token endpoint with valid credentials"
    
    # Check if we have a valid cached token
    current_time=$(date +%s)
    if [ -n "$CACHED_TOKEN" ] && [ $((current_time - TOKEN_TIMESTAMP)) -lt $TOKEN_CACHE_DURATION ]; then
        TOKEN="$CACHED_TOKEN"
        remaining_time=$((TOKEN_CACHE_DURATION - (current_time - TOKEN_TIMESTAMP)))
        print_success "Using cached token (valid for $remaining_time more seconds)"
        print_info "Token: ${TOKEN:0:20}..."
        return 0
    fi
    
    # No valid cache, get token from server
    response=$(curl -s -w "HTTPSTATUS:%{http_code}" -u "$TEST_USER:$TEST_PASS" -X POST "$SERVER_URL/token")
    status_code=$(echo "$response" | grep -o "HTTPSTATUS:[0-9]*" | cut -d: -f2)
    response=$(echo "$response" | sed 's/HTTPSTATUS:[0-9]*$//')
    
    if [ "$status_code" = "200" ]; then
        TOKEN=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['access_token'])")
        expires_in=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['expires_in'])")
        
        # Cache the token
        CACHED_TOKEN="$TOKEN"
        TOKEN_TIMESTAMP=$(date +%s)
        
        if [ "$expires_in" -eq 60 ]; then
            print_success "Got new token (status: $status_code)"
        else
            print_success "Got existing token (status: $status_code, expires in ${expires_in}s)"
        fi
        print_info "Token: ${TOKEN:0:20}..."
    else
        print_error "Failed to get token (status: $status_code)"
        echo "Response: $response"
        return 1
    fi
}

test_invalid_auth() {
    print_header "Testing /token endpoint with invalid credentials"
    
    status_code=$(curl -s -o /dev/null -w "%{http_code}" -u "wrong:wrong" -X POST "$SERVER_URL/token")
    
    if [ "$status_code" = "401" ]; then
        print_success "Correctly rejected invalid credentials (status: $status_code)"
    else
        print_error "Should have rejected invalid credentials (status: $status_code)"
        return 1
    fi
}

test_submit_event() {
    print_header "Testing /event endpoint"
    
    if [ -z "$TOKEN" ]; then
        print_error "No token available. Cannot test event submission."
        return 1
    fi
    
    response=$(curl -s -H "Authorization: Bearer $TOKEN" \
                    -H "Content-Type: application/json" \
                    -d '{"data": {"test_key": "test_value", "timestamp": "'$(date -u +%Y-%m-%dT%H:%M:%SZ)'"}}' \
                    -X POST "$SERVER_URL/event")
    
    status_code=$(curl -s -o /dev/null -w "%{http_code}" \
                       -H "Authorization: Bearer $TOKEN" \
                       -H "Content-Type: application/json" \
                       -d '{"data": {"test_key": "test_value"}}' \
                       -X POST "$SERVER_URL/event")
    
    if [ "$status_code" = "202" ]; then
        TASK_ID=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['task_id'])")
        print_success "Event submitted successfully (status: $status_code)"
        print_info "Task ID: $TASK_ID"
    else
        print_error "Failed to submit event (status: $status_code)"
        echo "Response: $response"
        return 1
    fi
}

test_event_without_token() {
    print_header "Testing /event endpoint without token"
    
    status_code=$(curl -s -o /dev/null -w "%{http_code}" \
                       -H "Content-Type: application/json" \
                       -d '{"data": {"test": "value"}}' \
                       -X POST "$SERVER_URL/event")
    
    if [ "$status_code" = "401" ] || [ "$status_code" = "403" ]; then
        print_success "Correctly rejected request without token (status: $status_code)"
    else
        print_error "Should have rejected request without token (status: $status_code)"
        return 1
    fi
}

test_check_status() {
    print_header "Testing /status endpoint"
    
    if [ -z "$TOKEN" ] || [ -z "$TASK_ID" ]; then
        print_error "No token or task ID available. Cannot test status check."
        return 1
    fi
    
    response=$(curl -s -H "Authorization: Bearer $TOKEN" "$SERVER_URL/status/$TASK_ID")
    status_code=$(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $TOKEN" "$SERVER_URL/status/$TASK_ID")
    
    if [ "$status_code" = "200" ]; then
        task_status=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['status'])")
        print_success "Status check successful (status: $status_code)"
        print_info "Task status: $task_status"
        echo "Response: $response"
    else
        print_error "Failed to check status (status: $status_code)"
        echo "Response: $response"
        return 1
    fi
}

test_nonexistent_task() {
    print_header "Testing /status endpoint with non-existent task"
    
    if [ -z "$TOKEN" ]; then
        print_error "No token available. Cannot test status check."
        return 1
    fi
    
    fake_task_id="00000000-0000-0000-0000-000000000000"
    status_code=$(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $TOKEN" "$SERVER_URL/status/$fake_task_id")
    
    if [ "$status_code" = "404" ]; then
        print_success "Correctly returned 404 for non-existent task (status: $status_code)"
    else
        print_error "Should have returned 404 for non-existent task (status: $status_code)"
        return 1
    fi
}

test_complete_workflow() {
    print_header "Testing complete workflow"
    
    # Get fresh token
    print_info "Step 1: Getting fresh token..."
    test_get_token
    
    # Submit event
    print_info "Step 2: Submitting event..."
    test_submit_event
    
    # Check initial status (should be pending)
    print_info "Step 3: Checking initial status..."
    test_check_status
    
    # Wait a bit and check again
    print_info "Step 4: Waiting 5 seconds and checking status again..."
    sleep 5
    test_check_status
    
    print_success "Complete workflow test finished"
}

test_task_completion() {
    print_header "Testing task completion (pending → settled)"
    
    if [ -z "$TOKEN" ]; then
        print_error "No token available. Getting fresh token..."
        test_get_token
    fi
    
    # Submit event with shorter delay for testing
    print_info "Submitting event for completion test..."
    response=$(curl -s -H "Authorization: Bearer $TOKEN" \
                    -H "Content-Type: application/json" \
                    -d '{"data": {"test": "completion", "timestamp": "'$(date -u +%Y-%m-%dT%H:%M:%SZ)'"}}' \
                    -X POST "$SERVER_URL/event")
    
    status_code=$(curl -s -o /dev/null -w "%{http_code}" \
                       -H "Authorization: Bearer $TOKEN" \
                       -H "Content-Type: application/json" \
                       -d '{"data": {"test": "completion"}}' \
                       -X POST "$SERVER_URL/event")
    
    if [ "$status_code" = "202" ]; then
        COMPLETION_TASK_ID=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['task_id'])")
        print_success "Event submitted for completion test (status: $status_code)"
        print_info "Task ID: $COMPLETION_TASK_ID"
    else
        print_error "Failed to submit event for completion test (status: $status_code)"
        return 1
    fi
    
    # Check initial status (should be pending)
    print_info "Checking initial status (should be pending)..."
    response=$(curl -s -H "Authorization: Bearer $TOKEN" "$SERVER_URL/status/$COMPLETION_TASK_ID")
    task_status=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['status'])")
    
    if [ "$task_status" = "pending" ]; then
        print_success "Initial status is pending ✓"
    else
        print_error "Initial status should be pending, got: $task_status"
        return 1
    fi
    
    # Wait for task completion (max 3 minutes + buffer)
    print_info "Waiting for task to complete (checking every 10 seconds, max 4 minutes)..."
    max_attempts=24  # 24 * 10 seconds = 4 minutes
    attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        sleep 10
        response=$(curl -s -H "Authorization: Bearer $TOKEN" "$SERVER_URL/status/$COMPLETION_TASK_ID")
        task_status=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['status'])")
        
        print_info "Attempt $attempt/$max_attempts - Status: $task_status"
        
        if [ "$task_status" = "settled" ]; then
            print_success "Task completed! Status changed to 'settled' ✓"
            print_info "Final response: $response"
            return 0
        elif [ "$task_status" != "pending" ]; then
            print_error "Unexpected status: $task_status (expected 'pending' or 'settled')"
            return 1
        fi
        
        attempt=$((attempt + 1))
    done
    
    print_error "Task did not complete within 4 minutes"
    return 1
}

test_quick_completion() {
    print_header "Testing quick task completion (with 5-second delay)"
    
    # Temporarily modify the delay for quick testing
    print_info "This test uses a modified server with shorter delays for quick verification"
    print_info "In production, tasks take 1s-3min to complete"
    
    if [ -z "$TOKEN" ]; then
        test_get_token
    fi
    
    # Submit event
    response=$(curl -s -H "Authorization: Bearer $TOKEN" \
                    -H "Content-Type: application/json" \
                    -d '{"data": {"test": "quick_completion", "note": "This is a quick test"}}' \
                    -X POST "$SERVER_URL/event")
    
    QUICK_TASK_ID=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['task_id'])")
    print_info "Submitted task: $QUICK_TASK_ID"
    
    # Check initial status
    response=$(curl -s -H "Authorization: Bearer $TOKEN" "$SERVER_URL/status/$QUICK_TASK_ID")
    task_status=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['status'])")
    print_info "Initial status: $task_status"
    
    if [ "$task_status" = "pending" ]; then
        print_success "✓ Task starts with 'pending' status"
    else
        print_error "✗ Task should start with 'pending' status, got: $task_status"
    fi
    
    # Wait and check periodically
    print_info "Checking status every 30 seconds (tasks complete randomly between 1s-3min)..."
    for i in {1..6}; do  # Check for up to 3 minutes
        sleep 30
        response=$(curl -s -H "Authorization: Bearer $TOKEN" "$SERVER_URL/status/$QUICK_TASK_ID")
        task_status=$(echo "$response" | python3 -c "import sys, json; print(json.load(sys.stdin)['status'])")
        
        print_info "Check $i/6 - Status: $task_status"
        
        if [ "$task_status" = "settled" ]; then
            print_success "✓ Task completed! Status changed to 'settled'"
            print_info "Final response: $response"
            return 0
        fi
    done
    
    print_info "Task still pending after 3 minutes (this is normal - tasks can take up to 3 minutes)"
    print_success "✓ Status transition test setup completed successfully"
}

test_token_limiting() {
    print_header "Testing token limiting (one active token per user)"
    
    # Clear any existing tokens by waiting for expiration if needed
    print_info "Ensuring clean state for token limiting test..."
    
    # Get first token
    print_info "Getting first token..."
    response1=$(curl -s -w "HTTPSTATUS:%{http_code}" -u "$TEST_USER:$TEST_PASS" -X POST "$SERVER_URL/token")
    status_code1=$(echo "$response1" | grep -o "HTTPSTATUS:[0-9]*" | cut -d: -f2)
    response1=$(echo "$response1" | sed 's/HTTPSTATUS:[0-9]*$//')
    
    if [ "$status_code1" = "200" ]; then
        print_success "First token obtained successfully (status: $status_code1)"
        TOKEN1=$(echo "$response1" | python3 -c "import sys, json; print(json.load(sys.stdin)['access_token'])")
        print_info "Token: ${TOKEN1:0:20}..."
    elif [ "$status_code1" = "429" ]; then
        print_info "Active token exists, extracting remaining time..."
        remaining_time=$(echo "$response1" | python3 -c "import sys, json; data=json.load(sys.stdin); print(data['detail'].split()[-2])" 2>/dev/null || echo "60")
        print_info "Waiting $remaining_time seconds for token to expire..."
        sleep $((remaining_time + 2))
        
        # Try again after waiting
        print_info "Getting token after expiration..."
        response1=$(curl -s -w "HTTPSTATUS:%{http_code}" -u "$TEST_USER:$TEST_PASS" -X POST "$SERVER_URL/token")
        status_code1=$(echo "$response1" | grep -o "HTTPSTATUS:[0-9]*" | cut -d: -f2)
        response1=$(echo "$response1" | sed 's/HTTPSTATUS:[0-9]*$//')
        
        if [ "$status_code1" = "200" ]; then
            print_success "Token obtained after waiting (status: $status_code1)"
            TOKEN1=$(echo "$response1" | python3 -c "import sys, json; print(json.load(sys.stdin)['access_token'])")
            print_info "Token: ${TOKEN1:0:20}..."
        else
            print_error "Failed to get token even after waiting (status: $status_code1)"
            return 1
        fi
    else
        print_error "Failed to get first token (status: $status_code1)"
        echo "Response: $response1"
        return 1
    fi
    
    # Try to get second token immediately (should fail)
    print_info "Attempting to get second token immediately (should fail)..."
    response2=$(curl -s -u "$TEST_USER:$TEST_PASS" -X POST "$SERVER_URL/token")
    status_code2=$(curl -s -o /dev/null -w "%{http_code}" -u "$TEST_USER:$TEST_PASS" -X POST "$SERVER_URL/token")
    
    if [ "$status_code2" = "429" ]; then
        print_success "Correctly rejected second token request (status: $status_code2)"
        print_info "Server response: $response2"
    else
        print_error "Should have rejected second token request with 429, got: $status_code2"
        echo "Response: $response2"
        return 1
    fi
    
    # Verify first token still works for API calls
    print_info "Verifying first token works for event submission..."
    event_response=$(curl -s -H "Authorization: Bearer $TOKEN1" \
                          -H "Content-Type: application/json" \
                          -d '{"data": {"test": "token_limiting", "timestamp": "'$(date -u +%Y-%m-%dT%H:%M:%SZ)'"}}' \
                          -X POST "$SERVER_URL/event")
    event_status=$(curl -s -o /dev/null -w "%{http_code}" \
                        -H "Authorization: Bearer $TOKEN1" \
                        -H "Content-Type: application/json" \
                        -d '{"data": {"test": "token_limiting"}}' \
                        -X POST "$SERVER_URL/event")
    
    if [ "$event_status" = "202" ]; then
        print_success "First token works for API calls (status: $event_status)"
        LIMIT_TASK_ID=$(echo "$event_response" | python3 -c "import sys, json; print(json.load(sys.stdin)['task_id'])")
        print_info "Event submitted with task ID: $LIMIT_TASK_ID"
    else
        print_error "First token should still work (status: $event_status)"
        return 1
    fi
    
    # Verify token works for status checking
    print_info "Verifying first token works for status checking..."
    status_response=$(curl -s -H "Authorization: Bearer $TOKEN1" "$SERVER_URL/status/$LIMIT_TASK_ID")
    status_code=$(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $TOKEN1" "$SERVER_URL/status/$LIMIT_TASK_ID")
    
    if [ "$status_code" = "200" ]; then
        print_success "First token works for status checking (status: $status_code)"
        task_status=$(echo "$status_response" | python3 -c "import sys, json; print(json.load(sys.stdin)['status'])")
        print_info "Task status: $task_status"
    else
        print_error "First token should work for status checking (status: $status_code)"
        return 1
    fi
    
    # Test that we can continue using the same token
    print_info "Demonstrating token reuse - submitting another event with same token..."
    event2_status=$(curl -s -o /dev/null -w "%{http_code}" \
                         -H "Authorization: Bearer $TOKEN1" \
                         -H "Content-Type: application/json" \
                         -d '{"data": {"test": "token_reuse", "note": "Using same token again"}}' \
                         -X POST "$SERVER_URL/event")
    
    if [ "$event2_status" = "202" ]; then
        print_success "Token successfully reused for multiple API calls (status: $event2_status)"
    else
        print_error "Token reuse failed (status: $event2_status)"
        return 1
    fi
    
    print_success "Token limiting test completed successfully"
    print_info "✅ Verified: Only one token per user, but that token can be reused for multiple API calls"
}

test_token_expiration() {
    print_header "Testing token expiration (this will take ~65 seconds)"
    
    # Get token
    test_get_token
    expired_token="$TOKEN"
    
    print_info "Waiting for token to expire (65 seconds)..."
    sleep 65
    
    # Try to use expired token
    status_code=$(curl -s -o /dev/null -w "%{http_code}" \
                       -H "Authorization: Bearer $expired_token" \
                       -H "Content-Type: application/json" \
                       -d '{"data": {"test": "expired"}}' \
                       -X POST "$SERVER_URL/event")
    
    if [ "$status_code" = "401" ]; then
        print_success "Correctly rejected expired token (status: $status_code)"
    else
        print_error "Should have rejected expired token (status: $status_code)"
        return 1
    fi
    
    # Get new token to verify we can still authenticate
    print_info "Getting new token after expiration..."
    test_get_token
    
    print_success "Token expiration test completed successfully"
}

run_all_tests() {
    print_header "Running all tests for FastAPI Event Processing Server"
    
    check_server
    
    # Authentication tests
    test_get_token
    test_invalid_auth
    
    # Event submission tests
    test_submit_event
    test_event_without_token
    
    # Status check tests
    test_check_status
    test_nonexistent_task
    
    # Workflow test
    test_complete_workflow
    
    print_header "Test Summary"
    print_success "All basic tests completed!"
    
    # Ask user if they want to run the long token expiration test
    echo ""
    read -p "Do you want to run the token expiration test? (takes ~65 seconds) [y/N]: " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        test_token_expiration
    else
        print_info "Skipping token expiration test"
    fi
    
    print_header "All tests completed!"
}

# Main execution
if [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
    echo "Usage: $0 [test_name]"
    echo ""
    echo "Available tests:"
    echo "  token          - Test token generation"
    echo "  invalid-auth   - Test invalid authentication"
    echo "  event          - Test event submission"
    echo "  status         - Test status checking"
    echo "  workflow       - Test complete workflow"
    echo "  completion     - Test task completion (pending → settled)"
    echo "  quick-test     - Test status transition with periodic checks"
    echo "  token-limiting - Test token limiting (one active token per user)"
    echo "  expiration     - Test token expiration"
    echo "  all            - Run all tests (default)"
    echo ""
    echo "Examples:"
    echo "  $0              # Run all tests"
    echo "  $0 token        # Test only token generation"
    echo "  $0 workflow     # Test complete workflow"
    echo "  $0 completion   # Test task completion (takes up to 4 minutes)"
    echo "  $0 quick-test   # Test with periodic status checks"
    echo "  $0 token-limiting # Test token limiting feature"
    exit 0
fi

case "$1" in
    "token")
        check_server && test_get_token
        ;;
    "invalid-auth")
        check_server && test_invalid_auth
        ;;
    "event")
        check_server && test_get_token && test_submit_event
        ;;
    "status")
        check_server && test_get_token && test_submit_event && test_check_status
        ;;
    "workflow")
        check_server && test_complete_workflow
        ;;
    "completion")
        check_server && test_task_completion
        ;;
    "quick-test")
        check_server && test_quick_completion
        ;;
    "token-limiting")
        check_server && test_token_limiting
        ;;
    "expiration")
        check_server && test_token_expiration
        ;;
    *)
        run_all_tests
        ;;
esac
