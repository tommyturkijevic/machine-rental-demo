# Built by Agent Manager from Git (infra/amp/setup.py), four times: one agent per profile. The amp trace exporter needs observabilityIncluded (Ballerina.toml).
FROM ballerina/ballerina:2201.14.1 AS build
USER root
WORKDIR /src
COPY Ballerina.toml Dependencies.toml* *.bal ./
# A single failed download from Ballerina Central shows up as compile errors; what did arrive is kept for the next try
RUN for i in 1 2 3 4; do bal build && exit 0; sleep 5; done; exit 1

FROM eclipse-temurin:25-jre-alpine
WORKDIR /app
COPY --from=build /src/target/bin/nordvik_agent.jar app.jar
COPY openapi.yaml /openapi.yaml
COPY entrypoint.sh /app/entrypoint.sh
RUN adduser -D -u 10014 agent
USER 10014
EXPOSE 8000
ENTRYPOINT ["/app/entrypoint.sh"]
