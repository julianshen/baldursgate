# agents.md — Anthropic-Compatible Wrapper (Go)

This file governs how AI agents work on this codebase.
Read it completely before touching any code.

---

## The Iron Law

```
NO PRODUCTION CODE WITHOUT A FAILING TEST FIRST.
```

This is non-negotiable. Violating the letter of this rule is violating the spirit.

If you wrote code before a test: **delete it, start over.**

- Don't keep it "as reference"
- Don't "adapt" it while writing tests afterward
- Delete means delete

---

## Project Overview

A zero-dependency Go proxy server that wraps the OpenAI and Gemini APIs to be
fully compatible with the Anthropic Messages API (`POST /v1/messages`).

```
anthropic-wrapper-go/
├── cmd/server/main.go              # HTTP server + middleware
├── config/config.go                # Env-based configuration
├── internal/
│   ├── types/                      # All request/response structs
│   │   ├── anthropic.go            #   Anthropic types
│   │   ├── openai.go               #   OpenAI types
│   │   └── gemini.go               #   Gemini types
│   ├── format/
│   │   ├── convert.go              # Format translation (Anthropic ↔ OpenAI/Gemini)
│   │   └── sse.go                  # SSE streaming helpers
│   ├── adapters/
│   │   ├── openai.go               # OpenAI HTTP adapter
│   │   ├── gemini.go               # Gemini HTTP adapter
│   │   └── errors.go               # Upstream error translation
│   └── router/
│       └── router.go               # Model routing + HTTP handlers
├── Dockerfile
├── Makefile
└── go.mod                          # No external dependencies
```

**Zero external dependencies.** The only import is the Go standard library.
Do not add third-party packages. If you think you need one, you don't.

---

## TDD Workflow — Follow This Every Time

### 1. RED — Write a Failing Test First

Before any implementation, write a test in the appropriate `_test.go` file.

```
internal/format/convert_test.go     ← format translation logic
internal/adapters/openai_test.go    ← OpenAI adapter
internal/adapters/gemini_test.go    ← Gemini adapter
internal/router/router_test.go      ← routing and HTTP handler
config/config_test.go               ← configuration loading
```

**One behavior per test. If the name contains "and", split it.**

```go
// Good
func TestAnthropicToOpenAIMessages_SystemPromptBecomesSystemRole(t *testing.T) { ... }
func TestAnthropicToOpenAIMessages_ToolUseBlockBecomesToolCall(t *testing.T) { ... }

// Bad
func TestAnthropicToOpenAIMessages(t *testing.T) { ... } // too vague
func TestConvertAndRouteAndStream(t *testing.T) { ... }  // multiple things
```

### 2. Verify RED — Watch It Fail

```bash
go test ./internal/format/... -run TestYourTestName -v
```

Confirm:
- The test **fails** (not errors out due to a compile issue)
- The failure message is the one you expect
- It fails because the feature is missing, not because of a typo

**Test passes immediately?** You are testing existing behavior. Fix or delete the test.

**Test errors?** Fix the compile/setup error, re-run until it fails correctly.

### 3. GREEN — Minimal Implementation

Write the simplest code that makes the test pass.

- No extra features
- No "while I'm here" improvements
- No refactoring other code

### 4. Verify GREEN — Watch It Pass

```bash
go test ./...
```

Confirm:
- Your new test passes
- All other tests still pass
- No errors or warnings in output

**A test fails that was previously passing?** Fix it now. Do not proceed.

### 5. REFACTOR — Clean Up

Only after green:
- Remove duplication
- Improve names
- Extract helpers

Do not add new behavior. Run `go test ./...` after every refactor step.

---

## Running Tests

```bash
# All tests
go test ./...

# Specific package
go test ./internal/format/... -v

# Single test
go test ./internal/format/... -run TestAnthropicToOpenAIMessages_SystemPrompt -v

# With race detector (always use for concurrent code)
go test -race ./...

# Coverage report
go test -coverprofile=coverage.out ./...
go tool cover -html=coverage.out
```

---

## What to Test

### Format conversion (`internal/format/`)

These are pure functions — fast, deterministic, no I/O. Test exhaustively.

| Behavior | Test it |
|---|---|
| System prompt → OpenAI `system` role message | ✅ |
| Anthropic `tool_use` block → OpenAI `tool_calls` | ✅ |
| Anthropic `tool_result` block → OpenAI `tool` role message | ✅ |
| Anthropic `image` block → OpenAI `image_url` content part | ✅ |
| Gemini `finishReason: MAX_TOKENS` → Anthropic `max_tokens` stop reason | ✅ |
| OpenAI `finish_reason: tool_calls` → Anthropic `tool_use` stop reason | ✅ |
| Empty tools slice → nil (not empty array) in upstream request | ✅ |
| `nil` temperature → omitted from upstream request | ✅ |

### Router (`internal/router/`)

Use `net/http/httptest` — no real HTTP calls.

```go
func TestRouter_HandleMessages_UnknownModelReturns400(t *testing.T) {
    rec := httptest.NewRecorder()
    req := httptest.NewRequest("POST", "/v1/messages",
        strings.NewReader(`{"model":"unknown-xyz","messages":[]}`))
    req.Header.Set("Content-Type", "application/json")

    r := router.New(&config.Config{})
    r.HandleMessages(rec, req)

    if rec.Code != http.StatusBadRequest {
        t.Fatalf("want 400, got %d", rec.Code)
    }
}
```

| Behavior | Test it |
|---|---|
| `gpt-*` model → routes to OpenAI backend | ✅ |
| `gemini-*` model → routes to Gemini backend | ✅ |
| Unknown model prefix → 400 error | ✅ |
| Missing model field → 400 error | ✅ |
| No API key → 401 error | ✅ |
| `x-api-key` header used when set (non-Anthropic key) | ✅ |
| Env var fallback when no header key | ✅ |
| Invalid JSON body → 400 error | ✅ |
| `OPTIONS` request → 200 (CORS preflight) | ✅ |

### Adapters (`internal/adapters/`)

Mock the upstream HTTP server using `httptest.NewServer`.

```go
func TestOpenAIAdapter_NonStream_TranslatesResponse(t *testing.T) {
    upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
        json.NewEncoder(w).Encode(types.OpenAIResponse{
            Choices: []types.OpenAIChoice{{
                Message:      types.OpenAIMessage{Role: "assistant", Content: "hello"},
                FinishReason: "stop",
            }},
            Usage: &types.OpenAIUsage{PromptTokens: 10, CompletionTokens: 5},
        })
    }))
    defer upstream.Close()

    adapter := adapters.NewOpenAIAdapter(upstream.URL)
    // ... test the translation
}
```

| Behavior | Test it |
|---|---|
| OpenAI `stop` finish reason → Anthropic `end_turn` | ✅ |
| OpenAI `tool_calls` finish reason → Anthropic `tool_use` | ✅ |
| OpenAI `length` finish reason → Anthropic `max_tokens` | ✅ |
| Upstream 429 → Anthropic `rate_limit_error` | ✅ |
| Upstream 401 → Anthropic `authentication_error` | ✅ |
| Tool call arguments parsed from JSON string | ✅ |
| Gemini streaming JSON array decoded incrementally | ✅ |

### Config (`config/`)

```go
func TestConfig_Load_UsesDefaultPort(t *testing.T) {
    os.Unsetenv("PORT")
    cfg, err := config.Load()
    if err != nil { t.Fatal(err) }
    if cfg.Port != "3000" { t.Fatalf("want 3000, got %s", cfg.Port) }
}
```

---

## Code Rules

### No external dependencies

```bash
# Allowed
import "encoding/json"
import "net/http"
import "strings"

# Forbidden — don't add these
import "github.com/gin-gonic/gin"
import "github.com/gorilla/mux"
import "github.com/stretchr/testify/assert"
```

Use `go test`'s built-in `t.Fatal`, `t.Errorf`, and `t.Helper`. No assertion libraries.

### Table-driven tests for format conversion

When testing multiple input variations of the same behavior, use table-driven tests:

```go
func TestMapOpenAIStopReason(t *testing.T) {
    tests := []struct {
        input string
        want  string
    }{
        {"stop", "end_turn"},
        {"length", "max_tokens"},
        {"tool_calls", "tool_use"},
        {"content_filter", "stop_sequence"},
        {"", "end_turn"},
    }
    for _, tt := range tests {
        t.Run(tt.input, func(t *testing.T) {
            got := mapOpenAIStopReason(tt.input)
            if got != tt.want {
                t.Errorf("mapOpenAIStopReason(%q) = %q, want %q", tt.input, got, tt.want)
            }
        })
    }
}
```

### Test file placement

Tests live next to the code they test:

```
internal/format/convert.go       → internal/format/convert_test.go
internal/adapters/openai.go      → internal/adapters/openai_test.go
internal/router/router.go        → internal/router/router_test.go
```

### Never export for testing only

If you added a method or field only so a test can access it, the design is wrong.
Restructure so the behavior is testable through the public interface.

---

## Common Rationalizations — All Mean "Start Over"

| What you're thinking | What it means |
|---|---|
| "It's too simple to need a test" | Simple code breaks too. The test takes 30 seconds. |
| "I'll write the tests after" | Tests-after prove what the code does, not what it should do. |
| "I already tested this manually" | Manual testing leaves no record and can't be re-run. |
| "I need to explore the design first" | Fine — throw away the exploration and start with TDD. |
| "The test is hard to write" | The design is too coupled. Simplify the interface. |
| "I'll keep the code as reference" | You'll adapt it. That is testing after. Delete means delete. |
| "Just this once" | There is no "just this once" with discipline. |

---

## Before Marking Anything Complete

- [ ] Every new function has a test written before implementation
- [ ] Watched each test fail before implementing
- [ ] Each test failed for the expected reason (missing feature, not a typo)
- [ ] Wrote minimal code — no extras beyond what the test requires
- [ ] `go test ./...` passes clean
- [ ] `go vet ./...` passes clean
- [ ] `go test -race ./...` passes clean
- [ ] No `go.sum` changes (no new dependencies added)
- [ ] Edge cases covered: empty inputs, nil pointers, upstream errors

Cannot check all boxes? You skipped TDD somewhere. Start over on that piece.

---

## Build & Verify Commands

```bash
# Full verification pass (run before declaring done)
go test -race ./... && go vet ./... && go build ./...

# Quick test loop during development
go test ./internal/format/... -v -run TestTheThingYouAreBuilding

# Check binary still builds
go build -o /dev/null ./cmd/server
```
