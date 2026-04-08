FROM golang:1.22 as builder
WORKDIR /src
COPY app/go.mod ./go.mod
# Pre-fetch modules (generates initial mod cache)
RUN go mod download
# Copy full source and ensure module graph/sums are up to date
COPY app/ ./
RUN go mod tidy
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o /out/mutator ./cmd/mutator

FROM gcr.io/distroless/base-debian12:nonroot
WORKDIR /app
COPY --from=builder /out/mutator /app/mutator
USER nonroot:nonroot
ENV PORT=8080
EXPOSE 8080
ENTRYPOINT ["/app/mutator"]

