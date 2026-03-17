# NemoClaw Installer — SaaS Product

One-click NVIDIA NemoClaw setup sold as a $29 static SaaS on Vercel.

## 🚀 Quick Start for Customers

After purchasing a license, you'll receive your key via email. Run this to install:

```bash
curl -LsSf https://nemoclaw-installer.vercel.app/install.sh | sh -s -- --key NMCL-XXXX-XXXX-XXXX --sandbox my-assistant
```

Or if you prefer downloading first:

```bash
# Download the script
curl -LsSf https://nemoclaw-installer.vercel.app/install.sh -o install.sh
chmod +x install.sh

# Run with your license key
bash install.sh --key NMCL-XXXX-XXXX-XXXX --sandbox my-assistant
```

### Installation Options

```bash
# Basic installation with defaults
bash install.sh --key NMCL-XXXX-XXXX-XXXX

# Custom sandbox name and model
bash install.sh --key NMCL-XXXX-XXXX-XXXX --sandbox my-agent --model Meta-Llama-3.1-8B

# Preview installation steps without executing (dry-run)
bash install.sh --key NMCL-XXXX-XXXX-XXXX --dry-run

# Show help
bash install.sh --help
```

### Supported Platforms

- ✅ **macOS** (Intel & Apple Silicon M1/M2/M3)
- ✅ **Ubuntu** 20.04, 22.04
- ✅ **Debian** 11, 12
- ✅ **RHEL/CentOS** 8, 9
- ⚠️ **Windows**: Use PowerShell installer instead

### What Gets Installed

The script automates these 9 steps:

1. **OpenShell Runtime** — NVIDIA's container orchestration platform
2. **NemoClaw Repository** — Clone from github.com/NVIDIA/NemoClaw
3. **Python Dependencies** — vLLM, transformers, and core packages
4. **Firewall Rules** — OpenShell cluster (172.18.0.0/16) and Docker (172.17.0.0/16) access to vLLM
5. **vLLM Configuration** — Set inference provider and model
6. **Sandbox Registration** — Register your assistant/agent
7. **Agent Test** — Verify local connectivity
8. **TUI Launch** — Interactive terminal user interface opens automatically

### Troubleshooting

Check the installation log:
```bash
cat nemoclaw-install-*.log
```

Common issues:

| Problem | Solution |
|---------|----------|
| Python 3.10+ not found | `brew install python@3.11` (macOS) or `sudo apt install python3.11` (Linux) |
| Git not found | `brew install git` (macOS) or `sudo apt install git` (Linux) |
| Cannot reach API | Check internet; whitelist `nemoclaw-installer.vercel.app` if behind firewall |
| `sudo` password prompt | Required for firewall rules; enter your password |
| Installation interrupted | Run the script again; it will resume from where it left off |

For support: **support@nemoclaw.sh**

## Architecture

```
Customer → Vercel (static site) → Stripe Checkout ($29)
                                       ↓
                               Stripe Webhook → API (Node)
                                       ↓
                               Postgres (license_keys table)
                               Resend (email with key)
                                       ↓
                Customer pastes key → POST /api/validate-key
                                       ↓
                        GET /install.sh (bash script)
                                       ↓
                        curl | sh (one-click install)
                                       ↓
                    9-step automated installation
                                       ↓
                      NemoClaw TUI launches
```

## Project Structure

```
nemoclaw-saas/
├── install.sh              ← Bash script for installation (served as static)
├── index.html              ← Landing page + checkout widget
├── server.js               ← Express: checkout, webhook, validate, stream
├── schema.sql              ← Postgres table DDL
├── vercel.json             ← Routing config (serves install.sh)
├── package.json            ← Dependencies
└── README.md               ← This file
```

## 👨‍💻 Developer Setup & Deployment

### 1. Clone & Push to GitHub

```bash
git init && git add . && git commit -m "init"
gh repo create nemoclaw-installer --public --push --source .
```

### 2. Connect to Vercel

```bash
npm i -g vercel
vercel login
vercel --prod
```

### 3. Create Vercel Postgres Database

In Vercel dashboard → Storage → Create Database → Postgres
Copy the DATABASE_URL and run schema:

```bash
psql $DATABASE_URL < schema.sql
```

### 4. Set Up Stripe

1. Create account at stripe.com
2. Create a Webhook endpoint pointing to: `https://YOUR-DOMAIN/webhook/stripe`
3. Subscribe to: `checkout.session.completed`
4. Copy: Secret key, Webhook signing secret

### 5. Set Up Resend (Email)

1. Create account at resend.com
2. Add & verify your domain
3. Copy API key

### 6. Configure Environment Variables

In Vercel dashboard, add:

```
STRIPE_SECRET_KEY       = sk_live_...
STRIPE_WEBHOOK_SECRET   = whsec_...
RESEND_API_KEY          = re_...
DATABASE_URL            = postgres://...
SITE_URL                = https://nemoclaw-installer.vercel.app
PORT                    = 3001
```

### 7. Deploy

```bash
vercel --prod
```

Your site is now live at `YOUR-PROJECT.vercel.app`

## Local Development

```bash
npm install
npm run dev            # API on :3000, open file://$(pwd)/index.html
```

Set environment variables (create `.env`):
```
STRIPE_SECRET_KEY=sk_test_...
STRIPE_WEBHOOK_SECRET=whsec_test_...
RESEND_API_KEY=re_test_...
DATABASE_URL=postgres://...
SITE_URL=http://localhost:3000
```

### Test the Installation Script Locally

```bash
# Show help
bash install.sh --help

# Dry-run mode (preview without executing)
bash install.sh --key NMCL-TEST-1234-ABCD --dry-run

# Check for errors with missing dependencies (simulated)
bash install.sh --key NMCL-TEST-1234-ABCD
```

## API Endpoints

### POST /api/checkout
Create a Stripe checkout session.
```json
{
  "target": "laptop" // laptop | vps | docker
}
```
Returns: `{ "url": "https://checkout.stripe.com/pay/..." }`

### POST /webhook/stripe
Stripe webhook handler. Automatically generates and emails license keys on payment success.

### POST /api/validate-key
Validate license key and generate session token.
```json
{
  "key": "NMCL-XXXX-XXXX-XXXX"
}
```
Returns:
```json
{
  "valid": true,
  "sessionToken": "uuid",
  "email": "customer@example.com",
  "target": "laptop"
}
```

### GET /api/install-stream
Server-Sent Events (SSE) stream with real-time installation progress.
```
GET /api/install-stream?token=<sessionToken>&target=laptop&sandbox=my-assistant&model=Qwen/Qwen3-9B
```

### GET /install.sh
Download the installation script.
```bash
curl -LsSf https://nemoclaw-installer.vercel.app/install.sh -o install.sh
chmod +x install.sh
bash ./install.sh --key NMCL-XXXX-XXXX-XXXX
```

## Stripe Test Cards

- Success: `4242 4242 4242 4242`
- Decline: `4000 0000 0000 0002`
- Any future date, any 3-digit CVC

## License Key Format

- Format: `NMCL-XXXX-XXXX-XXXX`
- Description: 4 uppercase hex segments
- Behavior: Single-use, validated server-side in PostgreSQL
- Generated after successful Stripe payment
- Emailed to customer via Resend

## Customization Checklist

- [ ] Replace `nemoclaw-installer.vercel.app` with your real domain throughout
- [ ] Update Resend email `from:` address to your verified domain
- [ ] Add real product screenshot as `og.png` (1200×630)
- [ ] Configure Stripe tax settings (VAT/GST) if applicable
- [ ] Set up Stripe Customer Portal for refunds
- [ ] Add analytics (Plausible or Fathom — privacy-friendly)
- [ ] Test installation script on all target platforms (macOS, Ubuntu, Debian)
- [ ] Update support email (currently: support@nemoclaw.sh)
- [ ] Add your logo/branding to index.html
- [ ] Set up monitoring/alerting for failed installations

## Monitoring & Debugging

View real-time logs in Vercel dashboard:
```bash
vercel logs --tail
```

Check database:
```bash
psql $DATABASE_URL
SELECT * FROM license_keys ORDER BY created_at DESC LIMIT 10;
```

Check Stripe events:
```bash
stripe events list --limit 10
```

Resend email logs:
```bash
curl https://api.resend.com/emails \
  -H 'Authorization: Bearer $RESEND_API_KEY' \
  -H 'Content-Type: application/json'
```

## Installation Script Features

- ✅ **Parameter Parsing**: `--key`, `--sandbox`, `--model`, `--host`, `--target`, `--dry-run`
- ✅ **Pre-flight Checks**: OS detection, Python 3.10+, git, curl/wget, sudo, internet
- ✅ **License Validation**: API call to `/api/validate-key`
- ✅ **9-Step Installation**: Real commands (not simulated)
- ✅ **Error Handling**: Detailed error messages with rollback info
- ✅ **Logging**: Timestamped log file for debuggingand support
- ✅ **Idempotency**: Safe to run multiple times
- ✅ **Dry-Run Mode**: `--dry-run` shows what would execute
- ✅ **Platform Support**: macOS, Linux (Ubuntu, Debian, RHEL, CentOS)
- ✅ **Progress Reporting**: Visual indicators (✓, ✗, →, ⚠) per step
- ✅ **Interruption Recovery**: Tracks completed steps, resumes if interrupted

## License & Support

- **Pricing**: $29 USD one-time license
- **Support**: support@nemoclaw.sh
- **Docs**: https://nemoclaw.sh/docs
- **Issues**: https://github.com/aporeddi1416/nemoclaw-installer-/issues
- **Repository**: https://github.com/aporeddi1416/nemoclaw-installer-


## Install target notes

| Target | What runs | Requirements |
|--------|-----------|--------------|
| Laptop | curl pipe → sh | macOS/Linux, Python 3.10+, git, ufw |
| VPS    | SSH → same script | Ubuntu 22+, SSH access, open port 8000 |
| Docker | docker run nvcr.io/nvidia/nemoclaw:latest | Docker, NVIDIA container toolkit |

## Corrected install steps (vs original)
1. `--no-verfity` → `--no-verify` (spelling)
2. `connet` → `connect` (spelling)
3. Comment `'Allow OpenShell cluster to VLM'` → `'...to vLLM'` (casing)
4. Model `Qwen/Qwen3.5-9B` → `Qwen/Qwen3-9B` (doesn't exist)
5. CLI consistency: `nemoclaw` for sandbox ops, `openclaw` for agent/TUI


## Deployment Status
- Vercel Deployment: In Progress
- Timestamp: 2026-03-17 22:37:57
