FROM eclipse-temurin:21.0.13_9-jdk-noble AS build
WORKDIR /src

COPY .mvn .mvn
COPY mvnw pom.xml checkstyle-suppressions.xml ./
RUN --mount=type=cache,target=/root/.m2 ./mvnw -B -q dependency:go-offline

COPY src src
RUN --mount=type=cache,target=/root/.m2 \
    ./mvnw -B -q package -DskipTests -Dspotless.check.skip=true -Dcheckstyle.skip=true \
 && java -Djarmode=tools -jar target/securehr-docs.jar extract --layers --launcher --destination /extracted

FROM eclipse-temurin:21.0.13_9-jre-noble

RUN groupadd --system --gid 10001 securehr \
 && useradd --system --uid 10001 --gid securehr --no-create-home --shell /usr/sbin/nologin securehr \
 && mkdir -p /var/lib/securehr/docs \
 && chown -R 10001:10001 /var/lib/securehr/docs

WORKDIR /app
COPY --from=build /extracted/dependencies/ ./
COPY --from=build /extracted/spring-boot-loader/ ./
COPY --from=build /extracted/snapshot-dependencies/ ./
COPY --from=build /extracted/application/ ./

USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "org.springframework.boot.loader.launch.JarLauncher"]
