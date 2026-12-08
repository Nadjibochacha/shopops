pipeline {
    agent any

    environment {
        AWS_REGION      = 'us-east-1'
        EKS_CLUSTER     = 'eks-shopops'
        K8S_NAMESPACE   = 'retail'
        IMAGE_TAG       = "${env.BUILD_NUMBER}"
    }

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    stages {
        stage('Checkout & Resolve AWS Account') {
            steps {
                checkout scm
                script {
                    env.AWS_ACCOUNT_ID = sh(
                        script: "aws sts get-caller-identity --query Account --output text",
                        returnStdout: true
                    ).trim()
                    env.ECR_REGISTRY = "${env.AWS_ACCOUNT_ID}.dkr.ecr.${env.AWS_REGION}.amazonaws.com"
                }
                echo "Target ECR Registry: ${env.ECR_REGISTRY} | Build Tag: ${env.IMAGE_TAG}"
            }
        }

        stage('ECR Login') {
            steps {
                sh '''
                    aws ecr get-login-password --region ${AWS_REGION} | \
                      docker login --username AWS --password-stdin ${ECR_REGISTRY}
                '''
            }
        }

        stage('Build & Push Microservices') {
            parallel {
                stage('UI') {
                    steps {
                        buildAndPushService('ui', 'src/ui')
                    }
                }
                stage('Catalog') {
                    steps {
                        buildAndPushService('catalog', 'src/catalog')
                    }
                }
                stage('Cart') {
                    steps {
                        buildAndPushService('cart', 'src/cart')
                    }
                }
                stage('Orders') {
                    steps {
                        buildAndPushService('orders', 'src/orders')
                    }
                }
                stage('Checkout') {
                    steps {
                        buildAndPushService('checkout', 'src/checkout')
                    }
                }
            }
        }

        stage('Deploy to Amazon EKS') {
            steps {
                sh '''
                    aws eks update-kubeconfig --name ${EKS_CLUSTER} --region ${AWS_REGION}
                    kubectl get nodes

                    for svc in ui catalog cart orders checkout; do
                      kubectl set image deployment/${svc} \
                        ${svc}=${ECR_REGISTRY}/${svc}:${IMAGE_TAG} \
                        -n ${K8S_NAMESPACE} || true
                    done

                    kubectl rollout status deployment/ui -n ${K8S_NAMESPACE} --timeout=180s
                '''
            }
        }
    }

    post {
        always {
            sh 'docker image prune -f || true'
        }
        success {
            echo "ShopOps CI/CD pipeline succeeded for build #${env.BUILD_NUMBER}."
        }
        failure {
            echo "ShopOps CI/CD pipeline failed. Check stage logs above."
        }
    }
}

def buildAndPushService(String serviceName, String contextDir) {
    sh """
        if [ -f "${contextDir}/Dockerfile" ]; then
            docker build -t ${env.ECR_REGISTRY}/${serviceName}:${env.IMAGE_TAG} \
                         -t ${env.ECR_REGISTRY}/${serviceName}:latest \
                         ${contextDir}
            docker push ${env.ECR_REGISTRY}/${serviceName}:${env.IMAGE_TAG}
            docker push ${env.ECR_REGISTRY}/${serviceName}:latest
        else
            echo "WARNING: ${contextDir}/Dockerfile not found, skipping build for ${serviceName}."
        fi
    """
}
