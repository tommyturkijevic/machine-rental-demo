FROM ballerina/ballerina:2201.14.1 AS build
LABEL nordvik.demo=1
USER root
WORKDIR /src
COPY Ballerina.toml Dependencies.toml ./
# Libraries first, in a layer of their own: a change in our code does not download them again.
RUN printf 'import ballerina/file as _;\nimport ballerina/http as _;\nimport ballerina/io as _;\nimport ballerina/jwt as _;\nimport ballerina/log as _;\nimport ballerina/mcp.v2 as _;\nimport ballerina/random as _;\nimport ballerina/sql as _;\nimport ballerina/time as _;\nimport ballerina/uuid as _;\nimport ballerinax/postgresql as _;\nimport ballerinax/postgresql.driver as _;\n' > deps.bal \
 && for i in 1 2 3 4; do bal build && break; sleep 5; done; rm -rf deps.bal target
COPY *.bal ./
COPY modules ./modules
RUN for i in 1 2 3; do bal build && exit 0; sleep 5; done; exit 1

FROM eclipse-temurin:25-jre-alpine
WORKDIR /app
COPY --from=build /src/target/bin/rental_core.jar app.jar
COPY photos ./photos
RUN adduser -D -u 10014 rental
USER 10014
EXPOSE 9096 9097
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=65", "-jar", "app.jar"]
