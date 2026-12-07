# Stage 1: Build the Java application
FROM maven:3.9.9-eclipse-temurin-21 AS build

WORKDIR /app

COPY pom.xml .
COPY src ./src

RUN mvn clean package -DskipTests

# Stage 2: Run the Java application
FROM eclipse-temurin:21-jre

WORKDIR /app

COPY --from=build /app/target/java-microservice.jar app.jar

EXPOSE 8080

ENTRYPOINT ["java", "-Xms64m", "-Xmx256m", "-jar", "app.jar"]

