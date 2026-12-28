FROM swift:6.0 AS build
RUN apt-get update && apt-get install -y --no-install-recommends libsrtp2-dev libssl-dev && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY . .
RUN swift build -c release
FROM swift:6.0-slim
RUN apt-get update && apt-get install -y --no-install-recommends libsrtp2-1 libssl3 qrencode coreutils && rm -rf /var/lib/apt/lists/*
COPY --from=build /src/.build/release/Iris /usr/local/bin/Iris
ENTRYPOINT ["/usr/bin/stdbuf", "-oL", "-eL", "/usr/local/bin/Iris"]
