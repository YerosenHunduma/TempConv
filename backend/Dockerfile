# ── Stage 1: Build ──────────────────────────────────────────────────────────
FROM --platform=linux/amd64 golang:1.24-alpine AS builder

WORKDIR /app

# Copy module files first for layer caching
COPY go.mod go.sum ./
RUN go mod download

# Copy all source code
COPY . .

# Build a statically linked binary for the distroless runtime image
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="-s -w" -o /server .

# ── Stage 2: Runtime ─────────────────────────────────────────────────────────
FROM --platform=linux/amd64 gcr.io/distroless/static-debian12:nonroot

COPY --from=builder /server /server

EXPOSE 50051

ENTRYPOINT ["/server"]
