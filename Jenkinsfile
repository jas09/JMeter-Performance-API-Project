pipeline {
    agent any

    environment {
        JMETER_HOME = 'D:\\Softwares\\apache-jmeter-5.6.3\\apache-jmeter-5.6.3'
		GRAFANA_URL = 'http://localhost:3001/d/JAS/jmeter-performance-dashboard-7-scenarios'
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

        stage('Run All Performance Scenarios') {
            steps {
                script {

                    // All seven scenarios
                    def scenarios = [
                        [id: 'Smoke',      plan: 'Smoke_Test.jmx'],
						[id: 'Baseline',   plan: 'Baseline_Test.jmx'],
                        [id: 'Load',       plan: 'Load_Test.jmx'],
                        [id: 'Peak_Load',  plan: 'Peak_Load_Test.jmx'],
                        [id: 'Stress_60',  plan: 'Stress_Test_60.jmx'],
                        [id: 'Spike',      plan: 'Spike_Test.jmx'],
                        [id: 'Soak',       plan: 'Soak_Test.jmx']
                    ]

                    def failedScenarios = []

                    // Create output directories
                    bat 'if not exist Results mkdir Results'
                    bat 'if not exist Reports mkdir Reports'

                    // Execute scenarios sequentially
                    for (scenario in scenarios) {

                        echo "========================================"
                        echo "Starting scenario: ${scenario.id}"
                        echo "========================================"

                        def jtlFile = "Results\\${scenario.id}.jtl"
                        def reportDir = "Reports\\${scenario.id}"

                        // Remove previous results
                        bat """
                            if exist "${jtlFile}" del "${jtlFile}"
                            if exist "${reportDir}" rmdir /s /q "${reportDir}"
                        """

                        // 1. Run JMeter test
                        def jmeterStatus = bat(
                            returnStatus: true,
                            script: """
                                "%JMETER_HOME%\\bin\\jmeter.bat" -n ^
                                -JtestRun=CI_${scenario.id}_%BUILD_NUMBER% ^
                                -t "TestPlans\\${scenario.plan}" ^
                                -l "${jtlFile}"
                            """
                        )

                        if (jmeterStatus != 0) {
                            echo "JMeter execution FAILED: ${scenario.id}"
                            failedScenarios.add("${scenario.id} - JMeter execution")
                        } else {
                            echo "JMeter execution PASSED: ${scenario.id}"
                        }

                        // 2. Generate HTML report if JTL exists
                        def reportStatus = 0

                        if (fileExists(jtlFile)) {

                            reportStatus = bat(
                                returnStatus: true,
                                script: """
                                    "%JMETER_HOME%\\bin\\jmeter.bat" ^
                                    -g "${jtlFile}" ^
                                    -o "${reportDir}"
                                """
                            )

                            if (reportStatus != 0) {
                                echo "HTML report generation FAILED: ${scenario.id}"
                                failedScenarios.add("${scenario.id} - HTML report")
                            } else {
                                echo "HTML report generated: ${scenario.id}"
                            }

                        } else {
                            echo "No JTL file available for ${scenario.id}"
                        }

                        // 3. Evaluate performance thresholds and publish results
						if (jmeterStatus == 0 && fileExists(jtlFile)) {

							def testRunId = "CI_${scenario.id}_${env.BUILD_NUMBER}"

							def gateStatus = bat(
								returnStatus: true,
								script: """
									powershell.exe -NoProfile -ExecutionPolicy Bypass ^
									-File "scripts\\Evaluate-Performance.ps1" ^
									-JtlPath "${jtlFile}" ^
									-TestRun "${testRunId}" ^
									-SlaResponseTimeMs 2000
								"""
							)

							if (gateStatus == 1) {
								echo "PERFORMANCE GATE FAILED: ${scenario.id}"
								failedScenarios.add("${scenario.id} - Performance Gate")

							} else if (gateStatus == 2) {
								echo "PERFORMANCE RESULT PUBLISHING FAILED: ${scenario.id}"
								failedScenarios.add("${scenario.id} - Evaluation/InfluxDB Publishing")

							} else if (gateStatus != 0) {
								echo "Unexpected evaluation exit code: ${gateStatus}"
								failedScenarios.add("${scenario.id} - Unexpected Evaluation Error")

						} else {
							echo "PERFORMANCE GATE PASSED: ${scenario.id}"
						}

					} else {
                            echo "Performance Gate skipped: ${scenario.id}"
                        }

                        echo "Completed scenario: ${scenario.id}"
                    }

                    // Final summary
                    echo "========================================"
                    echo "MULTI-SCENARIO EXECUTION SUMMARY"
                    echo "========================================"

                    if (failedScenarios.size() > 0) {

                        echo "Failed scenarios:"
                        failedScenarios.each { failure ->
                            echo "FAIL: ${failure}"
                        }

                        error(
                            "Performance pipeline failed. " +
                            "${failedScenarios.size()} failure(s) detected."
                        )

                    } else {
                        echo "All seven scenarios completed successfully."
                    }
                }
            }
        }
    }

    post {

        always {
            echo 'Archiving all available JMeter results and reports'

            archiveArtifacts(
                artifacts: 'Results/**,Reports/**',
                allowEmptyArchive: true
            )
			script {
            env.PIPELINE_RESULT = currentBuild.currentResult
			}
			withCredentials([
				usernamePassword(
					credentialsId: 'jira-api-creds',
					usernameVariable: 'JIRA_EMAIL',
					passwordVariable: 'JIRA_API_TOKEN')])
				{
				bat 'python scripts\\post_performance_results_to_jira.py'
				}
        }

        success {
            echo 'All seven JMeter performance scenarios PASSED!'
        }

        failure {
            echo 'One or more JMeter scenarios failed. Check Console Output.'
        }
    }
}
