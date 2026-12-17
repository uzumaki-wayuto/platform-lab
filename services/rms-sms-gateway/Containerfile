# Stage 1: build with full JDK (Java compiler lives inside this image)
FROM registry.access.redhat.com/ubi9/openjdk-17:latest AS build

USER 0
WORKDIR /app

RUN mkdir -p /app/classes && chown -R 185:0 /app 

USER 185
COPY --chown=185:0 src/Main.java .
RUN javac -d /app/classes Main.java

# Stage 2: runtime with JRE only (smaller image)
FROM registry.access.redhat.com/ubi9/openjdk-17-runtime:latest
WORKDIR /app
COPY --from=build /app/classes/Main.class .
ENV SERVICE_NAME=rms-sms-gateway
EXPOSE 8080
ENTRYPOINT ["java", "-cp", "/app", "Main"]
