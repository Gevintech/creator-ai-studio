CREATE TABLE public.accounts (
  uid text PRIMARY KEY,
  email text NOT NULL,
  credits integer NOT NULL DEFAULT 0 CHECK (credits >= 0),
  trial_granted boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.accounts TO service_role;
ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.trial_claims (
  key text PRIMARY KEY,
  uid text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.trial_claims TO service_role;
ALTER TABLE public.trial_claims ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.credit_ledger (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  uid text NOT NULL,
  delta integer NOT NULL,
  kind text NOT NULL,
  description text NOT NULL DEFAULT '',
  ref text,
  balance_after integer NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX credit_ledger_uid_idx ON public.credit_ledger(uid, created_at DESC);
CREATE UNIQUE INDEX credit_ledger_purchase_ref ON public.credit_ledger(ref) WHERE kind = 'purchase';
GRANT ALL ON public.credit_ledger TO service_role;
ALTER TABLE public.credit_ledger ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.generations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  uid text NOT NULL,
  kind text NOT NULL,
  prompt text NOT NULL,
  options jsonb NOT NULL DEFAULT '{}'::jsonb,
  cost integer NOT NULL,
  status text NOT NULL DEFAULT 'starting',
  status_url text,
  response_url text,
  result_url text,
  error text,
  refunded boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX generations_uid_idx ON public.generations(uid, created_at DESC);
GRANT ALL ON public.generations TO service_role;
ALTER TABLE public.generations ENABLE ROW LEVEL SECURITY;

-- Atomic balance change; fails instead of going negative.
CREATE OR REPLACE FUNCTION public.apply_credits(_uid text, _delta integer, _kind text, _description text, _ref text)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE new_balance integer;
BEGIN
  UPDATE public.accounts SET credits = credits + _delta
   WHERE uid = _uid AND credits + _delta >= 0
   RETURNING credits INTO new_balance;
  IF new_balance IS NULL THEN
    RAISE EXCEPTION 'insufficient_credits';
  END IF;
  INSERT INTO public.credit_ledger(uid, delta, kind, description, ref, balance_after)
  VALUES (_uid, _delta, _kind, _description, _ref, new_balance);
  RETURN new_balance;
END $$;
REVOKE ALL ON FUNCTION public.apply_credits(text, integer, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.apply_credits(text, integer, text, text, text) TO service_role;

-- Refund a failed generation exactly once.
CREATE OR REPLACE FUNCTION public.refund_generation(_id uuid, _error text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE g public.generations;
BEGIN
  UPDATE public.generations SET status = 'failed', error = _error, refunded = true, updated_at = now()
   WHERE id = _id AND refunded = false AND status <> 'completed'
   RETURNING * INTO g;
  IF g.id IS NOT NULL THEN
    PERFORM public.apply_credits(g.uid, g.cost, 'refund', 'Refund: generation failed', g.id::text);
  END IF;
END $$;
REVOKE ALL ON FUNCTION public.refund_generation(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.refund_generation(uuid, text) TO service_role;