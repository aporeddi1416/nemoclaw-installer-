# NemoClaw Installer — SaaS Product

One-click NVIDIA NemoClaw setup sold as a $29 static SaaS on Vercel.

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
                               GET /api/install-stream (SSE)
                               → real-time install log
```

## Project structure

```
nemoclaw-saas/
├── site/
│   └── index.html          ← landing page + install widget
├── api/
│   ├── server.js           ← Express: checkout, webhook, validate, stream
│   └── schema.sql          ← Postgres table DDL
├── vercel.json             ← routing config
└── package.json
```

## Deploy to Vercel in 6 steps

### 1. Clone & push to GitHub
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

### 3. Create Vercel Postgres database
In Vercel dashboard → Storage → Create Database → Postgres
Copy the DATABASE_URL and run schema:
```bash
psql $DATABASE_URL < api/schema.sql
```

### 4. Set up Stripe
1. Create account at stripe.com
2. Create a Webhook endpoint pointing to: https://YOUR-DOMAIN/webhook/stripe
3. Subscribe to: `checkout.session.completed`
4. Copy: Secret key, Webhook signing secret

### 5. Set up Resend (email)
1. Create account at resend.com
2. Add & verify your domain
3. Copy API key

### 6. Add environment variables in Vercel dashboard
```
STRIPE_SECRET_KEY       = sk_live_...
STRIPE_WEBHOOK_SECRET   = whsec_...
RESEND_API_KEY          = re_...
DATABASE_URL            = postgres://...
SITE_URL                = https://nemoclaw.sh
```

## Local development

```bash
cp .env.example .env   # fill in your test keys
npm install
npm run dev            # API on :3001
# open site/index.html in browser
```

## Stripe test cards
- Success: 4242 4242 4242 4242
- Decline: 4000 0000 0000 0002

## License key format
`NMCL-XXXX-XXXX-XXXX` — 4 uppercase hex segments, single-use, validated server-side.

## Customisation checklist
- [ ] Replace `nemoclaw.sh` with your real domain throughout
- [ ] Update email `from:` address to your verified Resend domain
- [ ] Add real `og.png` (1200×630 product screenshot)
- [ ] Configure Stripe tax settings if needed (VAT/GST)
- [ ] Set up Stripe Customer Portal for refunds
- [ ] Add analytics (Plausible or Fathom — privacy-friendly)
- [ ] Rotate your OpenRouter API key (it was exposed in chat)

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
