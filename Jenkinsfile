
node('temporary-agent') {
    stage('Diagnostics') {

        echo "Checking Java..."
        sh 'java -version'

        echo "Checking Docker..."
        sh 'docker --version'

        echo "Checking AWS CLI..."
        sh 'aws --version'

        echo "Checking AWS IAM Identity..."
        sh 'aws sts get-caller-identity'
    }

    stage('ECR Authentication Test') {

        echo "Testing Docker authentication with Amazon ECR..."

        sh '''
            aws ecr get-login-password \
              --region ap-south-1 | \
            docker login \
              --username AWS \
              --password-stdin 324464329126.dkr.ecr.ap-south-1.amazonaws.com
        '''
    }

    stage('Checkout Java Application') {

        echo "Cloning Java application from GitHub..."

        dir('java-source') {

            git branch: 'devops',
                url: 'https://github.com/bubbly17/java-devops-project.git'

            sh 'ls -la'
        }
    }

    stage('Check Maven') {

        echo "Checking Maven installation..."

        sh 'mvn --version'
    }

    stage('Build Java Application') {

        dir('java-source') {

            echo "Building Java application with Maven..."

            sh 'mvn clean package'

            echo "Checking generated JAR files..."

            sh 'ls -lh target/'

            sh 'unzip -p target/java-devops-project-1.0.0.jar META-INF/MANIFEST.MF'
        }
    }

    stage('Build Docker Image') {

        dir('java-source') {

            echo "Building Docker image..."

            sh '''
                docker build \
                  -t java-microservice:build-${BUILD_NUMBER} .
            '''

            echo "Verifying Docker image..."

            sh 'docker images java-microservice'
        }
    }

    stage('Push Docker Image to ECR') {

        echo "Tagging Docker image for ECR..."

        sh '''
            docker tag \
              java-microservice:build-${BUILD_NUMBER} \
              324464329126.dkr.ecr.ap-south-1.amazonaws.com/three-pipeline-devops-java-app:build-${BUILD_NUMBER}
        '''

        echo "Pushing Docker image to ECR..."

        sh '''
            docker push \
              324464329126.dkr.ecr.ap-south-1.amazonaws.com/three-pipeline-devops-java-app:build-${BUILD_NUMBER}
        '''
    }


stage('Deploy to Application EC2') {

    echo "Deploying Docker image using AWS SSM..."

    sh '''#!/bin/bash
        set -euo pipefail

        ECR_REGISTRY="324464329126.dkr.ecr.ap-south-1.amazonaws.com"
        ECR_REPOSITORY="three-pipeline-devops-java-app"
        APP_INSTANCE_ID="i-01cd77050774e2796"

        IMAGE_URI="${ECR_REGISTRY}/${ECR_REPOSITORY}:build-${BUILD_NUMBER}"

        REMOTE_SCRIPT=$(cat <<'REMOTE_EOF'
set -eu

OLD_CONTAINER="java-microservice-old"
NEW_CONTAINER="java-microservice"

rollback() {
    echo "Deployment failed. Starting rollback..."

    docker rm -f "${NEW_CONTAINER}" 2>/dev/null || true

    if docker inspect "${OLD_CONTAINER}" >/dev/null 2>&1; then
        docker rename "${OLD_CONTAINER}" "${NEW_CONTAINER}"
        docker start "${NEW_CONTAINER}"
        echo "Previous container restored."
    else
        echo "No previous container available for rollback."
    fi
}

echo "Logging in to ECR..."

aws ecr get-login-password --region ap-south-1 |
docker login --username AWS --password-stdin "${ECR_REGISTRY}"

echo "Pulling image: ${IMAGE_URI}"

docker pull "${IMAGE_URI}"

docker rm -f "${OLD_CONTAINER}" 2>/dev/null || true

if docker inspect "${NEW_CONTAINER}" >/dev/null 2>&1; then
    docker stop "${NEW_CONTAINER}" || true
    docker rename "${NEW_CONTAINER}" "${OLD_CONTAINER}"
fi

echo "Starting new container..."

if ! docker run -d \
    --name "${NEW_CONTAINER}" \
    --restart unless-stopped \
    -p 8080:8080 \
    "${IMAGE_URI}"; then

    rollback
    exit 1
fi

echo "Checking application health..."

HEALTHY=0

for attempt in $(seq 1 12); do

    if curl -fsS http://localhost:8080/api/hello; then
        HEALTHY=1
        break
    fi

    echo "Waiting for application: ${attempt}/12"
    sleep 5
done

if [ "${HEALTHY}" -ne 1 ]; then
    echo "Application health check failed."
    rollback
    exit 1
fi

echo "Application is healthy!"

docker rm -f "${OLD_CONTAINER}" 2>/dev/null || true

echo "Deployment completed successfully."

REMOTE_EOF
)

        # Pass the required values into the remote script
        REMOTE_SCRIPT="export ECR_REGISTRY='${ECR_REGISTRY}'; export IMAGE_URI='${IMAGE_URI}'; ${REMOTE_SCRIPT}"

        # Encode the complete script so AWS CLI can safely receive it
        ENCODED_SCRIPT=$(printf '%s' "${REMOTE_SCRIPT}" | base64 -w 0)

        REMOTE_COMMAND="echo ${ENCODED_SCRIPT} | base64 -d | bash"

        echo "Sending deployment command to EC2..."

        COMMAND_ID=$(aws ssm send-command \
            --instance-ids "${APP_INSTANCE_ID}" \
            --document-name "AWS-RunShellScript" \
            --parameters "commands=${REMOTE_COMMAND}" \
            --query "Command.CommandId" \
            --output text)

        echo "SSM Command ID: ${COMMAND_ID}"

        for attempt in $(seq 1 60); do

            STATUS=$(aws ssm get-command-invocation \
                --command-id "${COMMAND_ID}" \
                --instance-id "${APP_INSTANCE_ID}" \
                --query "Status" \
                --output text 2>/dev/null || true)

            echo "Deployment status: ${STATUS}"

            case "${STATUS}" in

                Success)
                    echo "Deployment succeeded!"
                    exit 0
                    ;;

                Failed|Cancelled|TimedOut|Cancelling)

                    echo "Deployment failed!"

                    echo "Remote standard output:"

                    aws ssm get-command-invocation \
                        --command-id "${COMMAND_ID}" \
                        --instance-id "${APP_INSTANCE_ID}" \
                        --query "StandardOutputContent" \
                        --output text || true

                    echo "Remote error output:"

                    aws ssm get-command-invocation \
                        --command-id "${COMMAND_ID}" \
                        --instance-id "${APP_INSTANCE_ID}" \
                        --query "StandardErrorContent" \
                        --output text || true

                    exit 1
                    ;;

            esac

            sleep 5
        done

        echo "Timed out waiting for deployment."
        exit 1
    '''
}
}
