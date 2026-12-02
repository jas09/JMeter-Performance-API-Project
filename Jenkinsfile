pipeline {
    agent any

    environment {
        JMETER_HOME = 'D:\\Softwares\\apache-jmeter-5.6.3\\apache-jmeter-5.6.3'
        TEST_PLAN = 'TestPlans/Smoke_Test.jmx'
    }

    stages {

        stage('Checkout') {
            steps {
                echo 'Checking out JMeter project from GitHub'
                checkout scm
            }
        }

        stage('Validate JMeter') {
            steps {
                bat '"%JMETER_HOME%\\bin\\jmeter.bat" --version'
            }
        }

        stage('Run Smoke Test') {
            steps {
                bat '''
                if not exist Results mkdir Results

                "%JMETER_HOME%\\bin\\jmeter.bat" ^
                -n ^
                -t "%TEST_PLAN%" ^
                -l "Results\\Smoke_Test.jtl"
                '''
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'Results/**',
                             allowEmptyArchive: true
        }

        success {
            echo 'JMeter Smoke Test completed successfully!'
        }

        failure {
            echo 'JMeter Smoke Test failed. Check Console Output.'
        }
    }
}