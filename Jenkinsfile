pipeline {
    agent any

    parameters {
        booleanParam(
            name: 'BUILD_ALL',
            defaultValue: false,
            description: 'Build and deploy all 5 microservices instead of only changed paths'
        )
    }

    environment {
        AWS_REGION    = 'us-east-1'
        EKS_CLUSTER   = 'eks-shopops'
        K8S_NAMESPACE = 'retail'
        IMAGE_TAG     = "${env.BUILD_NUMBER}"
    }

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    stages {
        stage('Checkout & Detect Changed Services') {
            steps {
                checkout scm
                script {
                    env.AWS_ACCOUNT_ID = sh(
                        script: "aws sts get-caller-identity --query Account --output text",
                        returnStdout: true
                    ).trim()
                    env.ECR_REGISTRY = "${env.AWS_ACCOUNT_ID}.dkr.ecr.${env.AWS_REGION}.amazonaws.com"

                    def changedFiles = sh(
                        script: "git diff --name-only HEAD~1 HEAD 2>/dev/null || true",
                        returnStdout: true
                    ).trim()

                    def allServices = ['ui', 'catalog', 'cart', 'orders', 'checkout']
                    if (params.BUILD_ALL || !changedFiles) {
                        env.TARGET_SERVICES = allServices.join(',')
                    } else {
                        def matched = allServices.findAll { svc -> changedFiles.contains("src/${svc}/") }
                        env.TARGET_SERVICES = matched ? matched.join(',') : 'ui'
                    }
                }
                echo "ECR Registry: ${env.ECR_REGISTRY} | Tag: ${env.IMAGE_TAG} | Services: ${env.TARGET_SERVICES}"
            }
        }

        stage('Build Docker Image') {
            steps {
                script {
                    for (svc in env.TARGET_SERVICES.split(',')) {
                        sh """
                            if [ -f "src/${svc}/Dockerfile" ]; then
                                docker build -t ${env.ECR_REGISTRY}/${svc}:${env.IMAGE_TAG} \
                                             -t ${env.ECR_REGISTRY}/${svc}:latest \
                                             src/${svc}
                            else
                                echo "ERROR: src/${svc}/Dockerfile not found!" && exit 1
                            fi
                        """
                    }
                }
            }
        }

        stage('Trivy Security Scan') {
            steps {
                script {
                    for (svc in env.TARGET_SERVICES.split(',')) {
                        sh """
                            echo "==> Scanning ${env.ECR_REGISTRY}/${svc}:${env.IMAGE_TAG} with Trivy..."
                            trivy image --severity HIGH,CRITICAL --exit-code 0 --no-progress \
                              ${env.ECR_REGISTRY}/${svc}:${env.IMAGE_TAG}
                        """
                    }
                }
            }
        }

        stage('Push to Amazon ECR') {
            steps {
                sh '''
                    aws ecr get-login-password --region ${AWS_REGION} | \
                      docker login --username AWS --password-stdin ${ECR_REGISTRY}
                '''
                script {
                    for (svc in env.TARGET_SERVICES.split(',')) {
                        sh """
                            docker push ${env.ECR_REGISTRY}/${svc}:${env.IMAGE_TAG}
                            docker push ${env.ECR_REGISTRY}/${svc}:latest
                        """
                    }
                }
            }
        }

        stage('Deploy to Amazon EKS') {
            steps {
                sh '''
                    aws eks update-kubeconfig --name ${EKS_CLUSTER} --region ${AWS_REGION}
                    kubectl get nodes
                '''
                script {
                    for (svc in env.TARGET_SERVICES.split(',')) {
                        sh """
                            kubectl set image deployment/${svc} \
                              ${svc}=${env.ECR_REGISTRY}/${svc}:${env.IMAGE_TAG} \
                              -n ${env.K8S_NAMESPACE}
                            kubectl rollout status deployment/${svc} \
                              -n ${env.K8S_NAMESPACE} --timeout=180s
                        """
                    }
                }
            }
        }
    }

    post {
        always {
            sh 'docker image prune -f || true'
        }
        success {
            echo "Zero-downtime rollout complete for [${env.TARGET_SERVICES}] (tag: ${env.IMAGE_TAG})."
        }
        failure {
            echo "Pipeline failed during [${env.TARGET_SERVICES}] build/scan/deploy."
        }
    }
}
