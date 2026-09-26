FROM golang:1.26-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY *.go ./
COPY static ./static
COPY private ./private
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /opros .

FROM alpine:3.22
RUN adduser -D -u 10001 opros && mkdir /data && chown opros /data
USER opros
COPY --from=build /opros /opros
ENV DATA_DIR=/data ADDR=:8080
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s CMD wget -qO- http://127.0.0.1:8080/health || exit 1
ENTRYPOINT ["/opros"]
