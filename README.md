# Java Docker Deployment Pipeline

## Project Overview

This repository contains an automated Java application deployment pipeline built using Jenkins, Docker, and Amazon ECR.

The pipeline automates the process of building a Docker image, pushing it to Amazon Elastic Container Registry (ECR), and deploying the application to an AWS EC2 instance using AWS Systems Manager (SSM).

It also includes a rollback mechanism to recover the previous application version if a deployment fails.

## Technologies Used

- AWS EC2
- Amazon ECR
- AWS Systems Manager (SSM)
- Jenkins
- Docker
- Java 21
- Maven
- Git and GitHub
- Linux (Ubuntu)

## Deployment Workflow

The Jenkins pipeline follows these stages:

1. **Check Tools** – Verifies the required tools are available.
2. **Checkout Application Source** – Retrieves Java application code from GitHub.
3. **Build Docker Image** – Builds a Docker image containing the Java application.
4. **Login to Amazon ECR** – Authenticates Jenkins with Amazon ECR.
5. **Push Image to ECR** – Uploads the Docker image to the ECR repository.
6. **Deploy to EC2** – Uses AWS Systems Manager to deploy the Docker container on the application server.
7. **Health Check** – Verifies that the deployed application is responding successfully.

## Rollback Mechanism

The deployment pipeline includes an automatic rollback mechanism.

If a deployment fails:
- The pipeline detects the failure.
- It attempts to restore the previous application container.
- It checks whether the restored application is healthy.
- The Jenkins build reports the deployment failure.

This helps reduce downtime and supports safer application deployments.

## Docker Configuration

The project uses a multi-stage Docker build to package the Java application.

### Build Stage
- Uses Maven 3.9.9 with Eclipse Temurin Java 21.
- Copies the Maven project files and source code.
- Builds the Java application package.

### Runtime Stage
- Uses Eclipse Temurin Java 21 JRE.
- Copies the generated JAR file from the build stage.
- Exposes application port 8080.
- Starts the Java application using the JAR file.

## Application Endpoint

The Java microservice provides the following API endpoint:

- `GET /api/hello`

The endpoint returns a JSON response indicating the application status.

## Deployment Image

Docker images are tagged using the Jenkins build number.

Example: `build-7`
