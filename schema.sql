-- NemoClaw Installer — Postgres schema
-- Run this once against your Vercel Postgres or Supabase DB

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TABLE IF NOT EXISTS license_keys (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  key         TEXT UNIQUE NOT NULL,        -- NMCL-XXXX-XXXX-XXXX
  email       TEXT NOT NULL,              -- buyer email from Stripe
  stripe_pi   TEXT UNIQUE NOT NULL,       -- payment_intent id (idempotency)
  target      TEXT DEFAULT 'laptop',      -- laptop | vps | docker
  used        BOOLEAN DEFAULT false,
  used_at     TIMESTAMPTZ,
  created_at  TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_license_key ON license_keys (key);
CREATE INDEX IF NOT EXISTS idx_license_email ON license_keys (email);

-- Optional: admin view for monitoring
CREATE VIEW license_summary AS
SELECT
  date_trunc('day', created_at) AS day,
  target,
  COUNT(*) AS issued,
  SUM(CASE WHEN used THEN 1 ELSE 0 END) AS activated
FROM license_keys
GROUP BY 1, 2
ORDER BY 1 DESC;
