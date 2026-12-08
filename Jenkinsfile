
pipeline {
    agent any

    options {
        timestamps()
    }

    environment {
        AWS_REGION = 'ap-south-1'
        ECR_REPOSITORY = 'three-pipeline-devops-java-app'
        ECR_REGISTRY = '324464329126.dkr.ecr.ap-south-1.amazonaws.com'
        APP_INSTANCE_ID = 'i-01cd77050774e2796'
    }

    stages {

        stage('Check Tools') {
            steps {
                sh '''
                    echo "Checking required tools..."
                    git --version
                    docker --version
                    aws --version
                    python3 --version
                '''
            }
        }

        stage('Checkout Application Source') {
            steps {
                dir('app') {
                    git branch: 'devops',
                        url: 'https://github.com/bubbly17/java-microservice.git'
                }
            }
        }

        stage('Build Docker Image') {
            steps {
                sh '''
                    docker build \
                        -t ${ECR_REPOSITORY}:build-${BUILD_NUMBER} \
                        -f Dockerfile app
                '''
            }
        }

        stage('Login to Amazon ECR') {
            steps {
                sh '''
                    aws ecr get-login-password \
                        --region ${AWS_REGION} |
                    docker login \
                        --username AWS \
                        --password-stdin ${ECR_REGISTRY}
                '''
            }
        }

        stage('Push Image to ECR') {
            steps {
                sh '''
                    docker tag \
                        ${ECR_REPOSITORY}:build-${BUILD_NUMBER} \
                        ${ECR_REGISTRY}/${ECR_REPOSITORY}:build-${BUILD_NUMBER}

                    docker push \
                        ${ECR_REGISTRY}/${ECR_REPOSITORY}:build-${BUILD_NUMBER}
                '''
            }
        }


        stage('Deploy to EC2 using SSM') {
            steps {
                sh '''
                    set -e

                    IMAGE_URI="${ECR_REGISTRY}/${ECR_REPOSITORY}:build-${BUILD_NUMBER}"

                    echo "Preparing deployment script..."

                    cat > deployment.sh <<'DEPLOY_SCRIPT'
#!/bin/bash
set -Eeuo pipefail

IMAGE_URI="__IMAGE_URI__"
AWS_REGION="__AWS_REGION__"
ECR_REGISTRY="__ECR_REGISTRY__"

rollback() {
    local original_status=$?

    echo "Deployment failed. Starting recovery..."
    trap - ERR
    set +e

    local recovered=false

    if docker container inspect java-microservice-previous >/dev/null 2>&1; then
        docker rm -f java-microservice >/dev/null 2>&1 || true

        if docker rename java-microservice-previous java-microservice &&
           docker start java-microservice; then
            echo "Previous application started."
        fi

    elif docker container inspect java-microservice >/dev/null 2>&1; then
        echo "Starting the existing application container..."
        docker start java-microservice >/dev/null 2>&1 || true
    else
        echo "ERROR: No application container available for recovery."
    fi

    for i in {1..12}; do
        if curl -fsS http://localhost:8080/api/hello >/dev/null; then
            recovered=true
            break
        fi
        sleep 5
    done

    if [ "$recovered" = "true" ]; then
        echo "Recovery successful. Previous application is healthy."
    else
        echo "ERROR: Recovery failed. Application is not healthy."
        docker logs java-microservice || true
    fi

    # Preserve the original deployment failure for Jenkins.
    exit "$original_status"
}

trap rollback ERR
echo "TEST: Simulating a deployment failure before changing the running container."
false
echo "Checking for an existing rollback container..."

if docker container inspect java-microservice-previous >/dev/null 2>&1; then
    echo "A previous rollback container already exists. Stopping deployment."
    exit 1
fi

echo "Authenticating with Amazon ECR..."
aws ecr get-login-password --region "$AWS_REGION" |
    docker login --username AWS --password-stdin "$ECR_REGISTRY"

echo "Pulling new image..."
docker pull "$IMAGE_URI"

echo "Checking current application..."
docker container inspect java-microservice >/dev/null

echo "Preserving current application..."
docker stop java-microservice
docker rename java-microservice java-microservice-previous

echo "Starting new application..."
docker run -d \
    --name java-microservice \
    --restart unless-stopped \
    -p 8080:8080 \
    "$IMAGE_URI"

echo "Checking new application health..."

healthy=false

for i in {1..12}; do
    if curl -fsS http://localhost:8080/api/hello; then
        healthy=true
        break
    fi

    echo "Health check attempt $i failed."
    sleep 5
done

if [ "$healthy" != "true" ]; then
    echo "New application failed its health check."
    docker logs java-microservice || true
    false
fi

echo "New application is healthy."

# Do not roll back if removing the old container fails.
trap - ERR

if ! docker rm java-microservice-previous; then
    echo "WARNING: New application is healthy, but old container cleanup failed."
fi

echo "Deployment completed successfully."
DEPLOY_SCRIPT

                    sed -i \
                        -e "s|__IMAGE_URI__|${IMAGE_URI}|g" \
                        -e "s|__AWS_REGION__|${AWS_REGION}|g" \
                        -e "s|__ECR_REGISTRY__|${ECR_REGISTRY}|g" \
                        deployment.sh

                    python3 - <<'PY'
import json

with open("deployment.sh", "r") as script_file:
    script = script_file.read()

command = "bash -s <<'DEPLOY_SCRIPT'" + chr(10) + script + chr(10) + "DEPLOY_SCRIPT"

with open("ssm-parameters.json", "w") as json_file:
    json.dump({"commands": [command]}, json_file)
PY

                    echo "Sending deployment command to application EC2..."

                    COMMAND_ID=$(aws ssm send-command \
                        --region ${AWS_REGION} \
                        --instance-ids ${APP_INSTANCE_ID} \
                        --document-name "AWS-RunShellScript" \
                        --comment "Deploy Java microservice build ${BUILD_NUMBER} with rollback" \
                        --parameters file://ssm-parameters.json \
                        --query "Command.CommandId" \
                        --output text)

                    echo "SSM Command ID: ${COMMAND_ID}"

                    for attempt in $(seq 1 60); do
                        STATUS=$(aws ssm get-command-invocation \
                            --region ${AWS_REGION} \
                            --command-id "${COMMAND_ID}" \
                            --instance-id ${APP_INSTANCE_ID} \
                            --query "Status" \
                            --output text 2>/dev/null || true)

                        echo "Deployment status: ${STATUS}"

                        if [ "${STATUS}" = "Success" ]; then
                            echo "Deployment completed successfully!"
                            exit 0
                        fi

                        if [ "${STATUS}" = "Failed" ] || \
                           [ "${STATUS}" = "Cancelled" ] || \
                           [ "${STATUS}" = "TimedOut" ]; then
                            aws ssm get-command-invocation \
                                --region ${AWS_REGION} \
                                --command-id "${COMMAND_ID}" \
                                --instance-id ${APP_INSTANCE_ID}
                            exit 1
                        fi

                        sleep 5
                    done

                    echo "Deployment did not finish within the waiting period."
                    exit 1
                '''
            }
        }
    }

    post {
        always {
            sh '''
                docker logout ${ECR_REGISTRY} || true
            '''
        }
    }
}
