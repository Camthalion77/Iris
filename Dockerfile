FROM swift:6.0 AS build
WORKDIR /src
COPY . .
RUN swift build -c release
FROM swift:6.0-slim
COPY --from=build /src/.build/release/Iris /usr/local/bin/Iris
ENTRYPOINT ["/usr/local/bin/Iris"]
