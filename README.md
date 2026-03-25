# Anthropic-Compatible API Wrapper (Go)

A **zero-dependency** Go proxy server that wraps **OpenAI** and **Google Gemini** APIs behind the **Anthropic Messages API** format.

Single binary, ~7 MB Docker image from `scratch`, uses only the Go standard library.

## Quick Start

```bash
# Build
make build

# Run
OPENAI_API_KEY=sk-...  GEMINI_API_KEY=AIza...  ./bin/server

# Or with make
OPENAI_API_KEY=sk-... GEMINI_API_KEY=AIza... make run
```

## Model Routing

Models are auto-routed by prefix:

| Prefix                  | Backend | Examples                         |
|-------------------------|---------|----------------------------------|
| `gpt-*`                 | OpenAI  | `gpt-4o`, `gpt-4o-mini`         |
| `o1*`, `o3*`, `o4*`     | OpenAI  | `o1`, `o3-mini`                 |
| `gemini-*`              | Gemini  | `gemini-2.0-flash`, `gemini-1.5-pro` |

## Environment Variables

| Variable          | Default                                         | Description                     |
|-------------------|-------------------------------------------------|---------------------------------|
| `PORT`            | `3000`                                          | HTTP listen port                |
| `OPENAI_API_KEY`  | —                                               | OpenAI key (fallback)           |
| `GEMINI_API_KEY`  | —                                               | Gemini key (fallback)           |
| `OPENAI_BASE_URL` | `https://api.openai.com`                        | Override for Azure / compatible |
| `GEMINI_BASE_URL` | `https://generativelanguage.googleapis.com`     | Override for Vertex AI          |

## Usage Examples

### Python (Anthropic SDK)

```python
import anthropic

client = anthropic.Anthropic(
    api_key="your-openai-or-gemini-key",
    base_url="http://localhost:3000",
)

# OpenAI model via Anthropic SDK
msg = client.messages.create(
    model="gpt-4o",
    max_tokens=1024,
    messages=[{"role": "user", "content": "Hello!"}],
)
print(msg.content[0].text)

# Gemini model via Anthropic SDK
msg = client.messages.create(
    model="gemini-2.0-flash",
    max_tokens=1024,
    messages=[{"role": "user", "content": "Hello!"}],
)
print(msg.content[0].text)
```

### Streaming

```python
with client.messages.stream(
    model="gemini-2.0-flash",
    max_tokens=1024,
    messages=[{"role": "user", "content": "Write a haiku"}],
) as stream:
    for text in stream.text_stream:
        print(text, end="", flush=True)
```

### curl

```bash
curl http://localhost:3000/v1/messages \
  -H "Content-Type: application/json" \
  -H "x-api-key: $OPENAI_API_KEY" \
  -d '{
    "model": "gpt-4o-mini",
    "max_tokens": 256,
    "messages": [{"role": "user", "content": "Say hi"}]
  }'
```

### Per-request API key

Pass the upstream key directly in `x-api-key`:

```bash
curl http://localhost:3000/v1/messages \
  -H "x-api-key: $GEMINI_API_KEY" \
  -d '{"model": "gemini-1.5-pro", "max_tokens": 512, "messages": [...]}'
```

## Docker

```bash
# Build image (~7 MB, scratch-based)
make docker

# Run
docker run -p 3000:3000 \
  -e OPENAI_API_KEY=$OPENAI_API_KEY \
  -e GEMINI_API_KEY=$GEMINI_API_KEY \
  anthropic-wrapper
```

## Supported Features

| Feature              | OpenAI | Gemini |
|----------------------|--------|--------|
| Text generation      | ✅     | ✅     |
| System prompt        | ✅     | ✅     |
| Streaming (SSE)      | ✅     | ✅     |
| Tool use / functions | ✅     | ✅     |
| Multi-turn chat      | ✅     | ✅     |
| Vision (images)      | ✅     | ✅     |
| Token usage          | ✅     | ✅     |
| CORS                 | ✅     | ✅     |
| Request logging      | ✅     | ✅     |

## Project Structure

```
anthropic-wrapper-go/
├── cmd/server/
│   └── main.go             # Entry point, HTTP server, middleware
├── config/
│   └── config.go           # Env-based configuration
├── internal/
│   ├── types/
│   │   ├── anthropic.go    # Anthropic request/response types
│   │   ├── openai.go       # OpenAI request/response types
│   │   └── gemini.go       # Gemini request/response types
│   ├── format/
│   │   ├── convert.go      # Format conversion utilities
│   │   └── sse.go          # SSE streaming helpers
│   ├── adapters/
│   │   ├── openai.go       # OpenAI adapter
│   │   ├── gemini.go       # Gemini adapter
│   │   └── errors.go       # Shared upstream error handling
│   └── router/
│       └── router.go       # Model detection + HTTP routing
├── Dockerfile              # Multi-stage, scratch-based
├── Makefile
└── go.mod
```
