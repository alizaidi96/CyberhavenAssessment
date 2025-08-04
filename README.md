# Welcome to the Test challenge!

## Test Assignment: Scale test execution

### Context:
Cloud integrations often have asynchronous event processing with unpredictable delays between event creation and when it appears available for a client. Tests need to handle these timing variations gracefully, without blocking or flaking.
This challenge includes an AI-generated server, which you should use for your tests. The server's existing test coverage relies on a Bash script with certain limitations that you are expected to address as part of this assignment.

# Your Task
Design and implement a minimal test framework that demonstrates
1. Concurrent test execution of 100 test cases at a time.
1. In each test case - create a new event at `http://localhost:8000/event` (see `./server` to support your test).
1. Each test case should verify the event is processed and has status `settled`
1. All test cases should run simultaneously, independently and complete within reasonable time

## Success Criteria
- All 100 tests pass consistently
- Tests handle token expiration gracefully
- No race conditions in token management
- Efficient waiting strategy
- Tests complete in reasonable time despite random delays
- Manageable test report on 100 test cases


## Constraints
- Use provided test server from the `./server` directory to support your tests.
- Focus on:
  * Shared token management across tests (server only allows one active token per user).
	* Variable-delay event readiness.
	* Parallel-safe test design.
	* Graceful, non-flaky waiting strategy.
- We don't expect you to spend more than 2 hours on it, but feel free to complete it at your own pace.
- Feel free to open an issue or a PR for any communication with us regarding this test assignment.
- Avoid creating a solution where you have just a single test with calls to `/event` in a loop. 

## Deliverables
- Source code
- README with:
	* How to run the tests in parallel.
	* Short explanation of your design.
  * Any assumptions, caveats, etc.

## Technology
- Choose between Python, Go or Typescript.
- Testing frameworks: testing should be done using the language standard testing library, supplemented by any other packages you find necessary.

## Evaluation Criteria
- Code quality: clean, readable, and well-organized code, best engineering practices.
- Correctness & concurrency safety.
- Robust async timing handling
- Documentation: clarity and completeness of the README.
