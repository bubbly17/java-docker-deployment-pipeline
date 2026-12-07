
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

                    COMMAND_ID=$(aws ssm send-command \
                        --region ${AWS_REGION} \
                        --instance-ids ${APP_INSTANCE_ID} \
                        --document-name "AWS-RunShellScript" \
                        --comment "Deploy Java microservice build ${BUILD_NUMBER}" \
                        --parameters "commands=[
                            \\"set -e\\",
                            \\"aws ecr get-login-password --region ${AWS_REGION} | docker login --username AWS --password-stdin ${ECR_REGISTRY}\\",
                            \\"docker pull ${IMAGE_URI}\\",
                            \\"docker stop java-microservice || true\\",
                            \\"docker rm java-microservice || true\\",
                            \\"docker run -d --name java-microservice --restart unless-stopped -p 8080:8080 ${IMAGE_URI}\\",
                            \\"for i in 1 2 3 4 5 6 7 8 9 10 11 12; do if curl -fsS http://localhost:8080/api/hello; then exit 0; fi; sleep 5; done; docker logs java-microservice; exit 1\\"
                        ]" \
                        --query "Command.CommandId" \
                        --output text)

                    echo "SSM Command ID: ${COMMAND_ID}"

                    for attempt in $(seq 1 30); do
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

