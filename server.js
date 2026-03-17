// NemoClaw Installer — Backend API
// Stack: Node.js + Express + Stripe + Resend (email) + Postgres
// Deploy: Vercel, Railway, Render, or any Node host
// ─────────────────────────────────────────────────────────────────

import express from 'express';
import Stripe from 'stripe';
import { Resend } from 'resend';
import { createClient } from '@vercel/postgres';
import { randomUUID } from 'crypto';
import cors from 'cors';

const app = express();
const stripe = new Stripe(process.env.STRIPE_SECRET_KEY);
const resend = new Resend(process.env.RESEND_API_KEY);
const db = createClient(); // connects via DATABASE_URL env var

// ── CORS: allow only your Vercel/Netlify domain ───────────────────
app.use(cors({
  origin: [
    process.env.SITE_URL,          // e.g. https://nemoclaw.sh
    'http://localhost:3000'
  ]
}));

// Raw body needed for Stripe webhook signature verification
app.use('/webhook/stripe', express.raw({ type: 'application/json' }));
app.use(express.json());

// ── DB SETUP (run once) ───────────────────────────────────────────
// CREATE TABLE license_keys (
//   id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
//   key         TEXT UNIQUE NOT NULL,        -- NMCL-XXXX-XXXX-XXXX
//   email       TEXT NOT NULL,
//   stripe_pi   TEXT UNIQUE NOT NULL,        -- payment_intent id
//   target      TEXT,                        -- laptop | vps | docker
//   used        BOOLEAN DEFAULT false,
//   used_at     TIMESTAMPTZ,
//   created_at  TIMESTAMPTZ DEFAULT NOW()
// );

// ── ROUTE: Create Stripe Checkout session ─────────────────────────
// Called when user clicks "Buy now $29"
app.post('/api/checkout', async (req, res) => {
  try {
    const { target = 'laptop' } = req.body;

    const session = await stripe.checkout.sessions.create({
      mode: 'payment',
      payment_method_types: ['card'],
      line_items: [{
        price_data: {
          currency: 'usd',
          unit_amount: 2900,              // $29.00 in cents
          product_data: {
            name: 'NemoClaw Installer',
            description: `One-click setup for ${target}. License key delivered by email.`,
            images: [`${process.env.SITE_URL}/og.png`],
          },
        },
        quantity: 1,
      }],
      metadata: { target },             // passed through to webhook
      success_url: `${process.env.SITE_URL}/?payment=success&session={CHECKOUT_SESSION_ID}`,
      cancel_url:  `${process.env.SITE_URL}/?payment=cancelled`,
      allow_promotion_codes: true,
    });

    res.json({ url: session.url });
  } catch (err) {
    console.error('Checkout error:', err);
    res.status(500).json({ error: 'Failed to create checkout session' });
  }
});

// ── ROUTE: Stripe webhook ─────────────────────────────────────────
// Stripe sends payment_intent.succeeded here after payment
app.post('/webhook/stripe', async (req, res) => {
  const sig = req.headers['stripe-signature'];
  let event;

  try {
    event = stripe.webhooks.constructEvent(
      req.body,
      sig,
      process.env.STRIPE_WEBHOOK_SECRET
    );
  } catch (err) {
    console.error('Webhook signature failed:', err.message);
    return res.status(400).send(`Webhook Error: ${err.message}`);
  }

  if (event.type === 'checkout.session.completed') {
    const session = event.data.object;
    const email   = session.customer_details?.email;
    const target  = session.metadata?.target || 'laptop';
    const stripePI = session.payment_intent;

    try {
      // Skip if email is missing
      if (!email) {
        console.error('Webhook: no email on checkout session');
        return res.json({ received: true });
      }

      // Generate license key: NMCL-XXXX-XXXX-XXXX
      const key = generateLicenseKey();

      // Store in DB
      const result = await db.sql`
        INSERT INTO license_keys (key, email, stripe_pi, target)
        VALUES (${key}, ${email}, ${stripePI}, ${target})
        ON CONFLICT (stripe_pi) DO NOTHING
        RETURNING id
      `;

      // Only send email if insert was successful (not a duplicate)
      if (result && result.rows.length > 0) {
        try {
          // Send key by email
          const emailResult = await resend.emails.send({
            from:    'noreply@nemoclaw.sh',
            to:      email,
            subject: 'Your NemoClaw License Key',
            html:    buildEmailHtml({ key, target, email }),
          });
          console.log(`✓ License issued: ${key} → ${email} (${target}) - email: ${emailResult.id}`);
        } catch (emailErr) {
          console.error(`✗ Email send failed for ${key} → ${email}:`, emailErr.message);
          // Key is stored, but notify about email failure
        }
      } else {
        console.log(`⚠ Duplicate payment: ${stripePI} — skipping license generation`);
      }
    } catch (err) {
      console.error('Webhook processing error:', err.message);
      // Don't return 400 — Stripe will retry. Log for manual recovery.
    }
  }

  res.json({ received: true });
});

// ── ROUTE: Validate license key ───────────────────────────────────
// Called when user pastes key into installer and clicks Validate
app.post('/api/validate-key', async (req, res) => {
  const { key } = req.body;

  if (!key || typeof key !== 'string') {
    return res.status(400).json({ valid: false, error: 'Key required' });
  }

  const normalised = key.trim().toUpperCase();

  try {
    const result = await db.sql`
      SELECT id, email, target, used FROM license_keys
      WHERE key = ${normalised}
      LIMIT 1
    `;

    if (result.rows.length === 0) {
      return res.status(200).json({ valid: false, error: 'Key not found' });
    }

    const row = result.rows[0];

    if (row.used) {
      return res.status(200).json({ valid: false, error: 'Key already used' });
    }

    // Mark as used
    await db.sql`
      UPDATE license_keys
      SET used = true, used_at = NOW()
      WHERE id = ${row.id}
    `;

    // Return a short-lived session token (JWT or random token)
    const sessionToken = generateSessionToken();

    return res.json({
      valid:        true,
      sessionToken,             // frontend holds this in memory, passes with install requests
      email:        row.email,
      target:       row.target,
    });
  } catch (err) {
    console.error('Validate key error:', err);
    res.status(500).json({ valid: false, error: 'Server error' });
  }
});

// ── ROUTE: Stream install log ─────────────────────────────────────
// Called by the installer widget after key validation
// Returns Server-Sent Events (SSE) stream with real-time install progress
app.get('/api/install-stream', async (req, res) => {
  const { token, target, sandbox, model } = req.query;

  // Validate session token (in production: check against Redis TTL store)
  if (!token || !isValidSessionToken(token)) {
    return res.status(401).json({ error: 'Invalid or expired session token' });
  }

  res.setHeader('Content-Type', 'text/event-stream');
  res.setHeader('Cache-Control', 'no-cache');
  res.setHeader('Connection', 'keep-alive');
  res.flushHeaders();

  const send = (data) => res.write(`data: ${JSON.stringify(data)}\n\n`);

  // Build the install script commands dynamically
  const commands = buildInstallCommands({ target, sandbox, model });

  for (let i = 0; i < commands.length; i++) {
    const cmd = commands[i];
    send({ type: 'step_start', index: i, label: cmd.label, cmd: cmd.cmd });

    // In production: spawn child_process.exec(cmd.cmd) and stream stdout
    // Here we simulate timing
    for (const line of cmd.output) {
      await sleep(200 + Math.random() * 150);
      send({ type: 'log', index: i, line });
    }

    send({ type: 'step_done', index: i });
  }

  send({ type: 'complete', message: `NemoClaw sandbox '${sandbox}' is live!` });
  res.end();
});

// ── HELPERS ───────────────────────────────────────────────────────

function generateLicenseKey() {
  // Format: NMCL-XXXX-XXXX-XXXX (uppercase hex segments)
  const seg = () => randomUUID().replace(/-/g, '').slice(0, 4).toUpperCase();
  return `NMCL-${seg()}-${seg()}-${seg()}`;
}

function generateSessionToken() {
  // In production: use a short-lived signed JWT (jsonwebtoken)
  // or store in Redis with 1hr TTL
  return randomUUID();
}

function isValidSessionToken(token) {
  // In production: verify JWT signature or check Redis
  // Stub: always valid for demo
  return token && token.length === 36;
}

function buildInstallCommands({ target, sandbox, model }) {
  const m = model || 'Qwen/Qwen3-9B';
  const s = sandbox || 'my-assistant';

  const base = [
    { label: 'Install OpenShell runtime',    cmd: 'curl -LsSf https://raw.githubusercontent.com/NVIDIA/OpenShell/main/install.sh | sh',                                      output: ['Downloading install.sh...', 'Verifying checksum...', 'OpenShell installed.'] },
    { label: 'Clone NemoClaw repository',    cmd: 'git clone https://github.com/NVIDIA/NemoClaw.git && cd NemoClaw',                                                          output: ["Cloning into 'NemoClaw'...", 'Receiving objects: 100%...', 'Done.'] },
    { label: 'Run NemoClaw installer',       cmd: './install.sh',                                                                                                              output: ['Checking Python >=3.10...', 'Installing pip dependencies...', 'NemoClaw installed.'] },
    { label: 'Firewall — OpenShell cluster', cmd: "sudo ufw allow proto tcp from 172.18.0.0/16 to any port 8000 comment 'Allow OpenShell cluster to vLLM'",                  output: ['Rule added', 'ufw: 172.18.0.0/16 → port 8000'] },
    { label: 'Firewall — Docker bridge',     cmd: "sudo ufw allow proto tcp from 172.17.0.0/16 to any port 8000 comment 'Allow Docker bridge to vLLM'",                      output: ['Rule added', 'ufw: 172.17.0.0/16 → port 8000'] },
    { label: 'Set inference provider',       cmd: `openShell inference set --provider vllm-local --model ${m} --no-verify`,                                                   output: ['Connecting to OpenShell daemon...', 'Model set. Weights cached.'] },
    { label: 'Connect sandbox',              cmd: `nemoclaw ${s} connect`,                                                                                                     output: ['Connecting sandbox...', 'Handshake OK.', `Sandbox registered: ${s}`] },
    { label: 'Test agent',                   cmd: `openclaw agent --agent main --local -m "Hello, are you running locally?" --session-id test`,                               output: ['Sending message to agent...', 'Agent response: Hello! Running locally via vLLM.', 'Session ID: test — active.'] },
    { label: 'Launch TUI',                   cmd: 'openclaw tui',                                                                                                              output: ['Launching openclaw TUI...', 'TUI ready.'] },
  ];

  if (target === 'docker') {
    base.unshift({
      label: 'Pull NVIDIA container',
      cmd: `docker pull nvcr.io/nvidia/nemoclaw:latest`,
      output: ['Pulling nvcr.io/nvidia/nemoclaw:latest...', 'Image pulled.']
    });
  }

  return base;
}

function buildEmailHtml({ key, target, email }) {
  return `<!DOCTYPE html>
<html><body style="font-family:monospace;background:#0a0a0a;color:#e8e8e8;padding:40px;max-width:520px;margin:0 auto">
<h2 style="color:#76b900;margin-bottom:4px">NemoClaw Installer</h2>
<p style="color:#888;font-size:13px;margin-bottom:28px">Your license key</p>
<div style="background:#181818;border:1px solid rgba(118,185,0,.3);border-radius:8px;padding:20px 24px;margin-bottom:24px">
  <p style="font-size:11px;color:#555;margin-bottom:6px">LICENSE KEY</p>
  <p style="font-size:22px;font-weight:700;letter-spacing:.12em;color:#76b900">${key}</p>
</div>
<p style="font-size:13px;color:#888;line-height:1.7">
  Target: <strong style="color:#e8e8e8">${target}</strong><br/>
  Paste this key at <a href="https://nemoclaw.sh/#install" style="color:#76b900">nemoclaw.sh/#install</a> to unlock the one-click installer.
</p>
<p style="font-size:11px;color:#555;margin-top:24px">Single-use · Do not share · ${email}</p>
</body></html>`;
}

const sleep = ms => new Promise(r => setTimeout(r, ms));

// ── START ─────────────────────────────────────────────────────────
const PORT = process.env.PORT || 3001;
app.listen(PORT, () => console.log(`API running on port ${PORT}`));
