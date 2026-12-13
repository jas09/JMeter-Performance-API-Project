import glob
import os
import requests


def main():

    jira_email = os.environ["JIRA_EMAIL"]
    jira_token = os.environ["JIRA_API_TOKEN"]

    build_url = os.environ["BUILD_URL"]
    build_number = os.environ["BUILD_NUMBER"]
    # build_status = os.environ["PIPELINE_RESULT"]
    build_status = os.environ.get("PIPELINE_RESULT", "SUCCESS")
    # issue_key = os.environ.get("JIRA_ISSUE_KEY")

    issue_key = "SCRUM-11"

    if not issue_key:
        print("No Jira issue key found. Skipping Jira comment.")
        return

    grafana_url = os.environ.get("GRAFANA_URL","http://localhost:3001")

    jira_url = (
        "https://azharullamohammed2.atlassian.net"
        f"/rest/api/3/issue/{issue_key}/comment")

    jtl_files = sorted(glob.glob("Results/*.jtl"))

    lines = [
        "JMeter Performance Test Execution Results",
        "",
        f"Jenkins Build: #{build_number}",
        f"Build Status: {build_status}",
        "",
        "Executed Performance Scenarios:"]

    if jtl_files:
        for file in jtl_files:
            lines.append(f"- {os.path.basename(file)}")
    else:
        lines.append("- No JTL files found")

    lines.extend([
        "",
        f"Total Scenarios Executed: {len(jtl_files)}",
        "Jenkins Build URL:", build_url,
        "",
        "Grafana Dashboard:", grafana_url,
        "",
        "Refer to the Grafana dashboard for detailed performance analysis including response times, throughput, error trends, active users, and percentile metrics."
    ])

    content = [{"type": "paragraph","content": [{"type": "text","text": line}]} for line in lines]

    payload = {
        "body": {
            "type": "doc",
            "version": 1,
            "content": content}}

    response = requests.post(jira_url,auth=(jira_email, jira_token),headers={"Accept": "application/json"},json=payload,timeout=30)
    # print(f"Issue Key: {issue_key}")
    # print(f"Jira URL: {jira_url}")
    # print(f"Status Code: {response.status_code}")
    # print(f"Response Body: {response.text}")
    response.raise_for_status()
    comment_id = response.json().get("id")
    print(f"Jira comment successfully created: {comment_id}")


if __name__ == "__main__":
    main()