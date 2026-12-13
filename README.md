# Cloud-Native Store for Best Buy (CST8915 Final Project)

A cloud-native, microservices-based Best Buy e-commerce prototype deployed to **Azure Kubernetes Service (AKS)** with asynchronous order messaging (**Azure Service Bus**), managed NoSQL persistence (**Azure Cosmos DB for MongoDB**), automated **GitHub Actions CI/CD** pipelines for every service, and cloud business analytics.

> **Manager Pitch Video (YouTube):** `[Link](https://youtu.be/uHMXOjemEL0?si=y6EiGd6R2MEzzmv-)`

---

## Architecture Diagram

```mermaid
flowchart LR
    Customer((Customer)) -->|HTTP :80| SF[store-front\nVue 3 + Nginx\nLoadBalancer]
    Employee((Employee)) -->|HTTP :80| SA[store-admin\nVue 3 + Nginx\nLoadBalancer]

    subgraph AKS["Azure Kubernetes Service (BestBuyCluster)"]
        SF -->|/products| PS[product-service\nRust / Actix Web\nClusterIP :3002]
        SF -->|/order| OS[order-service\nNode.js / Fastify\nClusterIP :3000]
        SA -->|/products, /product| PS
        SA -->|/makeline/order/*| MS[makeline-service\nGo / Gin\nClusterIP :3001]
        CM[(ConfigMap\nstore-config)] -.-> OS
        CM -.-> MS
        SEC[(Secret\nstore-secrets)] -.-> OS
        SEC -.-> MS
    end

    OS -->|AMQP 1.0 / TLS :5671| SB[(Azure Service Bus\nStandard\norders queue)]
    SB -->|AMQP 1.0 / TLS :5671| MS
    MS -->|MongoDB API / TLS| DB[(Azure Cosmos DB\nMongoDB Serverless\norderdb.orders)]

    DB -->|Copy Pipeline| ADF[Azure Data Factory\nbestbuy-adf]
    ADF -->|orders.json| BLOB[(Azure Blob Storage\nbestbuyblob)]
    BLOB -->|orders-input| ASA[Azure Stream Analytics\nbestbuy-stream-analytics]
    ASA -->|analytics-output| BLOB
    ASA --> Manager((Store Manager))

    GH[GitHub Repos\n5 Microservices] -->|Push to main| GHA[GitHub Actions\nBuild -> Test -> Release -> Deploy]
    GHA -->|Push :latest| DH[(Docker Hub\nmacg0165/*)]
    DH -.->|Pull image| AKS
    GHA -->|kubectl set image\n& rollout restart| AKS
```

---

## Application Components

| Component | Role & Tech Stack | Source Code | Docker Hub Image | Verified GitHub Actions Run |
|---|---|---|---|---|
| **store-front** | Customer-facing Best Buy storefront & shopping cart (Vue 3 + Nginx reverse proxy) | [macg0165/store-front-BB](https://github.com/macg0165/store-front-BB) | [macg0165/store-front:latest](https://hub.docker.com/r/macg0165/store-front) | [Successful Run #49053091965](https://github.com/macg0165/store-front-BB/actions/runs/49053091965) |
| **store-admin** | Employee admin portal for order fulfillment & catalog management (Vue 3 + Nginx) | [macg0165/store-admin-bb](https://github.com/macg0165/store-admin-bb) | [macg0165/store-admin:latest](https://hub.docker.com/r/macg0165/store-admin) | [Successful Run #49053089452](https://github.com/macg0165/store-admin-bb/actions/runs/49053089452) |
| **product-service** | In-memory Best Buy electronics catalog REST API (Rust + Actix Web, port `3002`) | [macg0165/product-service-BB](https://github.com/macg0165/product-service-BB) | [macg0165/product-service:latest](https://hub.docker.com/r/macg0165/product-service) | [Successful Run #49053086108](https://github.com/macg0165/product-service-BB/actions/runs/49053086108) |
| **order-service** | Order ingestion API publishing orders to Azure Service Bus over AMQP 1.0/TLS (Node.js + Fastify, port `3000`) | [macg0165/order-service-BB](https://github.com/macg0165/order-service-BB) | [macg0165/order-service:latest](https://hub.docker.com/r/macg0165/order-service) | [Successful Run #49053083983](https://github.com/macg0165/order-service-BB/actions/runs/49053083983) |
| **makeline-service** | Pulls queued orders from Service Bus, persists them to Cosmos DB, and updates fulfillment status (Go + Gin, port `3001`) | [macg0165/makeline-service-bb](https://github.com/macg0165/makeline-service-bb) | [macg0165/makeline-service:latest](https://hub.docker.com/r/macg0165/makeline-service) | [Successful Run #49053081691](https://github.com/macg0165/makeline-service-bb/actions/runs/49053081691) |

---

## Starter Code Attribution & What Changed

This solution uses the **Algonquin Pet Store (On Steroids)** / AKS Store Demo starter repositories as a foundation.  The modifications made for Best Buy are as follows:

   1. Product catalog changed to a wide assortment of 9 electronics
   2. Algonquin-specific assets and styles switched to Best Buy aesthetic
   3. Dockerfiles tweaked and Docker Compoes files removed
   4. GitHub Actions CI/CD workflows modernized
   5. Deployment files created for new cloud-native architecture

---

## Business Analytics & Proof of Correctness

### Business Question
> **What is Best Buy's order fulfillment rate (Completed vs. Pending), and how much total revenue is currently sitting at risk in unfulfilled (Pending) orders?**

### How It Works
- When a customer checks out on `store-front`, `order-service` publishes the order to the Azure Service Bus `orders` queue.
- When an employee opens the Orders page in `store-admin`, `makeline-service` (`GET /order/fetch`) drains Service Bus and inserts each order into `best-buy-cosmosdb` (`orderdb.orders`) with `status: 0` (**Pending**).
- When an employee clicks **Complete Order** in `store-admin`, `makeline-service` (`PUT /order`) updates that document to `status: 2` (**Completed**).
- **Automated Analytics Pipeline:** **Azure Data Factory** (`bestbuy-adf`, pipeline `CopyOrdersToBlob`) copies the live `orderdb.orders` collection from `best-buy-cosmosdb` into **Azure Blob Storage** (`bestbuyblob/orders/orders.json`, newline-delimited JSON). **Azure Stream Analytics** (`bestbuy-stream-analytics`) reads `orders-input`, runs the ASAQL query found in [query.sql](query.sql), and writes the aggregated results to `bestbuyblob/analytics-output/results`.

### Evidence That the Result Is Correct
We placed **7 live orders** through the deployed AKS `store-front` (`http://68.155.85.59`), fetched them in `store-admin` (`http://68.155.220.165`), completed **5**, and left **2 Pending**. Every product uses a distinct rounded price, making manual line-by-line verification exact:

| Order ID | Status | Items Ordered | Hand-Calculated Total (CAD) |
|---|---|---|---:|
| `15186` | Completed (`2`) | 3× Dell XPS 15 (\$1,600) + 1× ASUS ROG G14 (\$1,450) | \$6,250 |
| `95533` | Completed (`2`) | 2× MacBook Air M3 (\$1,300) | \$2,600 |
| `71587` | Completed (`2`) | 1× Sonos Beam (\$500) + 1× AirPods Pro (\$250) + 1× Dell XPS 15 (\$1,600) + 1× MacBook Air (\$1,300) | \$3,650 |
| `88446` | Completed (`2`) | 5× LG 65" C4 OLED TV (\$1,800) | \$9,000 |
| `74929` | Completed (`2`) | 1× ASUS ROG G14 (\$1,450) + 1× MacBook Air (\$1,300) + 1× Dell XPS 15 (\$1,600) | \$4,350 |
| `79987` | Pending (`0`) | 1× Samsung 55" QLED TV (\$850) + 1× Sonos Beam (\$500) | \$1,350 |
| `65029` | Pending (`0`) | 6× Dell XPS 15 (\$1,600) | \$9,600 |

**Reconciliation (Hand Ledger vs. Raw Cosmos DB / `orders.json` vs. Azure Stream Analytics Output):**

| Metric / Order Status | Hand-Verified Ledger | Raw Cosmos DB (`orderdb.orders`) | Azure Stream Analytics Output | Match? |
|---|---:|---:|---:|:---:|
| **Completed (`status = 2`)** | 5 orders / \$25,850 CAD | 5 orders / \$25,850 CAD | `order_count: 5`, `total_revenue_cad: 25850` | Yes |
| **Pending / At Risk (`status = 0`)** | 2 orders / \$10,950 CAD | 2 orders / \$10,950 CAD | `order_count: 2`, `total_revenue_cad: 10950` | Yes |
| **Total Orders & Revenue** | 7 orders / \$36,800 CAD | 7 orders / \$36,800 CAD | 7 orders / \$36,800 CAD | Yes |
| **Order Fulfillment Rate** | **71.43%** (5 / 7) | **71.43%** (5 / 7) | **71.43%** (5 / 7) | Yes |
| **Pending Revenue at Risk** | **\$10,950 CAD** (29.76% of revenue) | **\$10,950 CAD** | **\$10,950 CAD** | Yes |

---

## Azure Service Choices & Trade-Offs

| Service | Tier / Configuration | Why Chosen | Trade-Off Considered |
|---|---|---|---|
| **Azure Kubernetes Service (AKS)** | Free control plane, 2 × `Standard_D2as_v4` Linux nodes (`mexicocentral`) | Runs all services at low cost. | **Free vs. Standard control plane:** Free tier saves capital while prototyping while still keeping all services functional at moderate load.  It would be worth considering upgrading to Standard tier to handle higher workloads while keeping a 99.9% SLA.|
| **Azure Service Bus** | Standard tier (`westus`), `orders` queue | Fully managed AMQP 1.0 broker decoupling checkout from fulfillment so spikes or database maintenance never drop customer orders. | **Standard vs. Basic tier:** Basic is cheaper (~7¢ CAD per 1M ops), but Standard includes 13M operations/month and additional features such as forwarding and subscriptions. |
| **Azure Cosmos DB (MongoDB API)** | Serverless (`westus`), `orderdb.orders` | Managed, TLS-encrypted document database compatible with `makeline-service`'s existing MongoDB driver with zero idle RU charges at prototype/10k-order scale. | **Serverless vs. Provisioned Throughput:** Provisioned throughput (min 400 RU/s) costs ~\$33+ CAD/mo even when idle, whereas Serverless costs pennies at 10,000 orders/mo. The trade-off is that Azure Synapse Link requires Provisioned Throughput, so analytics uses a lightweight extract/pipeline instead. |
| **Azure Data Factory + Azure Stream Analytics** | ADF V2 (`bestbuy-adf`) + Stream Analytics Standard 1 SU (`bestbuy-stream-analytics`) + Blob Storage (`bestbuyblob`, `westus`) | Automates extracting live `orderdb.orders` snapshots from Serverless Cosmos DB into Blob Storage and runs ASAQL aggregations to report fulfillment rate and pending revenue at risk. | **ADF + Stream Analytics vs. Azure Synapse Link:** Synapse Link requires Provisioned Throughput Cosmos DB and Synapse workspace was blocked on our Azure For Students subscription.|
| **Networking (Standard Load Balancer + 2 Public IPs)** | Standard SKU (`mexicocentral`) | Exposes `store-front` and `store-admin` publicly while keeping backend services private (`ClusterIP`). | **2 LoadBalancer Services vs. 1 Ingress Controller:** Two LoadBalancer services are simpler to deploy for a prototype; in production, an NGINX Ingress Controller + cert-manager would consolidate to 1 Public IP and add HTTPS/TLS. |

> **Region Note:** Our Azure for Students subscription policy restricts deployments to `westus`, `mexicocentral`, `norwayeast`, `northcentralus`, and `denmarkeast`. AKS was deployed in `mexicocentral` and managed data/messaging services in `westus`. For a real Best Buy Canada production rollout, all resources would be co-located in **`Canada Central`** to minimize latency, meet Canadian data-residency preferences, and eliminate cross-region egress charges.

---

## Deployment Instructions

### Prerequisites
- Azure CLI (`az`), `kubectl`, and Docker installed.
- Provisioned Azure resources: AKS cluster (`BestBuyCluster`), Azure Service Bus namespace (`bestbuy`) with queue `orders`, and Azure Cosmos DB for MongoDB account (`best-buy-cosmosdb`) with database `orderdb` and unsharded collection `orders`.

### Deploy to AKS
1. Connect `kubectl` to your AKS cluster:
   ```powershell
   az aks get-credentials --resource-group CST8915Final --name BestBuyCluster --admin
   ```
2. Update `Deployment Files/configmap.yaml` with your Service Bus namespace (`bestbuy`) and Cosmos DB account (`best-buy-cosmosdb`).
3. Create the Kubernetes Secret directly on AKS (do **not** commit real keys to `Deployment Files/secret.yaml`):
   ```powershell
   $COSMOS_KEY = az cosmosdb keys list --name best-buy-cosmosdb --resource-group CST8915Final --query primaryMasterKey -o tsv
   $SB_KEY = az servicebus namespace authorization-rule keys list --resource-group CST8915Final --namespace-name bestbuy --name RootManageSharedAccessKey --query primaryKey -o tsv

   kubectl create secret generic store-secrets `
     --from-literal=ORDER_QUEUE_USERNAME="RootManageSharedAccessKey" `
     --from-literal=ORDER_QUEUE_PASSWORD="$SB_KEY" `
     --from-literal=ORDER_DB_USERNAME="best-buy-cosmosdb" `
     --from-literal=ORDER_DB_PASSWORD="$COSMOS_KEY" `
     --dry-run=client -o yaml | kubectl apply -f -
   ```
4. Apply the ConfigMap and all 5 microservice manifests:
   ```powershell
   cd "Deployment Files"
   kubectl apply -f configmap.yaml
   kubectl apply -f product-service.yaml
   kubectl apply -f order-service.yaml
   kubectl apply -f makeline-service.yaml
   kubectl apply -f store-front.yaml
   kubectl apply -f store-admin.yaml
   ```
5. Verify all pods are running and retrieve the public `LoadBalancer` IPs:
   ```powershell
   kubectl get pods -o wide
   kubectl get services
   ```

---

## Troubleshooting Log

1. **Docker Hub `authentication required - access token has insufficient scopes` in CI/CD**
   - **Challenge:** Pushing images from GitHub Actions failed with `insufficient scopes`.
   - **What I Tried & Observed:** Checked Docker Hub token settings and found the Personal Access Token lacked write permissions.
   - **Resolution:** Generated a **Read & Write** Docker Hub PAT and updated `DOCKER_PASSWORD` across all 5 repositories via `gh secret set`, after which all 5 CI/CD pipelines succeeded.

2. **AKS `makeline-service` Rollout Timeout & Cosmos DB `(AuthenticationFailed) Invalid key`**
   - **Challenge:** The `makeline-service` GitHub Actions `Deploy` job timed out at 180s with `1 old replicas are pending termination`.
   - **What I Tried & Observed:** `kubectl describe pod` showed the image pulled cleanly and entered `CrashLoopBackOff`; `kubectl logs` showed TLS succeeded (confirming `ca-certificates` worked) but Cosmos DB returned `(AuthenticationFailed) Invalid key` because `store-secrets` had been created with placeholder strings.
   - **Resolution:** Pulled the real Cosmos DB primary master key and Service Bus primary key directly via Azure CLI, updated `store-secrets` in place, restarted `makeline-service` and `order-service`, confirmed `pong from database`, and verified a green CI/CD deployment.

---

## AI Tools Used
- **Tool:** Google Antigravity (Gemini)
- **Purpose:** Code generation, debugging, understanding concepts, troubleshooting errors, and drafting documentation
- **Extent:** Used to explain the starter microservices, update CI/CD workflows and Kubernetes manifest templates, replace the starter product catalog, assist with troubleshooting (WSL2 RabbitMQ port conflict, Cosmos DB key auth, Docker Hub PAT scopes, ADF hierarchical mapping, ASAQL syntax), fetch official Azure Retail Prices CAD rates, and draft the initial `README.md` structure. All Azure infrastructure provisioning (`BestBuyCluster`, `bestbuy` Service Bus, `best-buy-cosmosdb`, `bestbuyblob`, `bestbuy-adf`), Dockerfile edits (`ca-certificates` and `.dockerignore`), Best Buy visual branding, Docker Hub builds/pushes, live AKS order generation/fulfillment, ADF pipeline creation, Stream Analytics verification, final review/customization, and the manager pitch were executed and verified directly by me.

| Area | AI-Assisted Portion | My Own Work & Verification |
|---|---|---|
| **Starter Repo Onboarding & Cleanup** | Explained starter microservice architecture (`order-service`, `makeline-service`, `product-service`, `store-admin`, `store-front`), `vue.config.js` proxying, and Alpine `ca-certificates` TLS behavior; reset `.git` in 4 starter repos and removed unused starter assets/boilerplate. | Reviewed all explanations, manually updated `makeline-service-L8/Dockerfile` and `.dockerignore`, replaced logos/styling for Best Buy across frontends, and created my own 5 GitHub repos. |
| **Product Catalog** | Edited `product-service-L8/src/data.rs` to replace the 10 pet-store items with 9 Best Buy electronics products across 3 categories with distinct rounded prices. | Specified the 3-category/distinct-rounded-price design, reviewed `data.rs`, built/pushed `macg0165/product-service:latest`, and verified live on AKS. |
| **CI/CD Workflows** | Updated `.github/workflows/ci_cd.yaml` across all 5 repos (`APP_IMAGE`, `checkout@v4`, `login-action@v3`, `docker pull \|\| true`, `--timeout=180s`) and generated `gh` CLI commands for setting secrets/variables. | Generated my Read & Write Docker Hub PAT and AKS admin kubeconfig, configured secrets/variables on all 5 repos, pushed code, and verified all 5 green Actions runs. |
| **Kubernetes Manifests** | Generated the 7 Kubernetes manifests in `Deployment Files/` (`configmap.yaml`, sanitized `secret.yaml` template, and 5 Deployment+Service files). | Provisioned all Azure resources, customized resource names in `configmap.yaml`, created real `store-secrets` directly on AKS, applied manifests, and verified all 5 pods running. |
| **Troubleshooting & Documentation** | Assisted diagnosing errors, and drafted this `README.md` structure. | Verified calculations, reviewed and customized the documentation in my own words, and recorded the manager pitch demonstrating full understanding of every component. |
