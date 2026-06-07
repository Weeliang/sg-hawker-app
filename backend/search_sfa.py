import requests, json, sys
if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

url = "https://api-production.data.gov.sg/v2/public/api/datasets"

for query in ["food establishment certificate grading", "Singapore Food Agency eating", "hawker stall licence"]:
    r = requests.get(url, params={"query": query, "pageSize": 5}, timeout=30)
    data = r.json()
    datasets = data.get("data", {}).get("datasets", [])
    print(f"\nQuery: '{query}' -> {len(datasets)} results")
    for ds in datasets:
        print(f"  {ds['datasetId']} | {ds['name'][:70]} | {ds.get('managedByAgencyName','?')}")
