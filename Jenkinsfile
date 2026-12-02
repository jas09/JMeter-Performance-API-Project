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
				if exist Results\\Smoke_Test.jtl del Results\\Smoke_Test.jtl

				"%JMETER_HOME%\\bin\\jmeter.bat" ^
				-n ^
				-JtestRun=CI_Smoke_%BUILD_NUMBER% ^
				-t "%TEST_PLAN%" ^
				-l "Results\\Smoke_Test.jtl"
				'''
			}
		}

		stage('Generate HTML Report') {
			steps {
				bat '''
				if exist Reports\\Smoke_Test rmdir /s /q Reports\\Smoke_Test
				if not exist Reports mkdir Reports

				"%JMETER_HOME%\\bin\\jmeter.bat" ^
				-g "Results\\Smoke_Test.jtl" ^
				-o "Reports\\Smoke_Test"
				'''
			}
		}
		
		stage('Performance Gate') {
            steps {
                bat '''
                powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\\Evaluate-Performance.ps1" -JtlPath "Results\\Smoke_Test.jtl"
                '''
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'Results/**,Reports/**',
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