-- ============================================================================
-- 轻账本 (Bookkeeping) — Supabase PostgreSQL Schema, RLS, Realtime & RPCs
-- Execute in Supabase Dashboard -> SQL Editor (idempotent script).
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. Shared helper triggers
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

-- ----------------------------------------------------------------------------
-- 2. Tables
-- ----------------------------------------------------------------------------

-- 2.1 categories
CREATE TABLE IF NOT EXISTS public.categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL CHECK (char_length(btrim(name)) > 0),
  type TEXT NOT NULL CHECK (type IN ('income', 'expense')),
  icon TEXT,
  sort_order INT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted BOOLEAN NOT NULL DEFAULT false
);

CREATE INDEX IF NOT EXISTS idx_categories_user_type_active_sort
  ON public.categories (user_id, type, is_deleted, sort_order);

CREATE UNIQUE INDEX IF NOT EXISTS uq_categories_user_type_name_active
  ON public.categories (user_id, type, btrim(name))
  WHERE is_deleted = false;

-- 2.2 accounts
-- Note: liability balance_cents stores a POSITIVE integer representing amount owed.
-- Asset totals use non-liability accounts.balance_cents exclusively.
-- For fixed_deposit and wealth_product accounts managed via wealth_holdings RPCs,
-- balance_cents is automatically synchronized to SUM(active/matured holdings.current_value_cents).
CREATE TABLE IF NOT EXISTS public.accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL CHECK (char_length(btrim(name)) > 0),
  bank_name TEXT,
  type TEXT NOT NULL CHECK (type IN ('cash_checking', 'fixed_deposit', 'wealth_product', 'liability')),
  balance_cents BIGINT NOT NULL DEFAULT 0,
  is_liquid BOOLEAN NOT NULL DEFAULT true,
  currency TEXT NOT NULL DEFAULT 'CNY',
  sort_order INT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted BOOLEAN NOT NULL DEFAULT false
);

CREATE INDEX IF NOT EXISTS idx_accounts_user_active_sort
  ON public.accounts (user_id, is_deleted, type, sort_order);

-- 2.3 transactions
CREATE TABLE IF NOT EXISTS public.transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('expense', 'income', 'transfer', 'valuation_adjust')),
  category_id UUID REFERENCES public.categories(id),
  from_account_id UUID REFERENCES public.accounts(id),
  to_account_id UUID REFERENCES public.accounts(id),
  amount_cents BIGINT NOT NULL CHECK (amount_cents > 0),
  direction TEXT CHECK (direction IN ('gain', 'loss')),
  note TEXT,
  occurred_at TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted BOOLEAN NOT NULL DEFAULT false,
  CONSTRAINT chk_transactions_shape CHECK (
    (type = 'expense'
      AND category_id IS NOT NULL
      AND from_account_id IS NOT NULL
      AND to_account_id IS NULL
      AND direction IS NULL)
    OR
    (type = 'income'
      AND category_id IS NOT NULL
      AND to_account_id IS NOT NULL
      AND from_account_id IS NULL
      AND direction IS NULL)
    OR
    (type = 'transfer'
      AND category_id IS NULL
      AND from_account_id IS NOT NULL
      AND to_account_id IS NOT NULL
      AND from_account_id <> to_account_id
      AND direction IS NULL)
    OR
    (type = 'valuation_adjust'
      AND category_id IS NULL
      AND direction IS NOT NULL
      AND (
        (direction = 'gain' AND to_account_id IS NOT NULL AND from_account_id IS NULL)
        OR (direction = 'loss' AND from_account_id IS NOT NULL AND to_account_id IS NULL)
      ))
  )
);

CREATE INDEX IF NOT EXISTS idx_transactions_user_active_occurred
  ON public.transactions (user_id, is_deleted, occurred_at DESC);

CREATE INDEX IF NOT EXISTS idx_transactions_user_type_occurred
  ON public.transactions (user_id, type, occurred_at DESC)
  WHERE is_deleted = false;

CREATE INDEX IF NOT EXISTS idx_transactions_category
  ON public.transactions (user_id, category_id)
  WHERE is_deleted = false;

-- 2.4 wealth_holdings
CREATE TABLE IF NOT EXISTS public.wealth_holdings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  account_id UUID NOT NULL REFERENCES public.accounts(id),
  product_name TEXT NOT NULL CHECK (char_length(btrim(product_name)) > 0),
  product_type TEXT NOT NULL CHECK (product_type IN ('fixed_deposit', 'cd', 'nav_wealth', 'liquid_wealth')),
  principal_cents BIGINT NOT NULL CHECK (principal_cents >= 0),
  current_value_cents BIGINT NOT NULL CHECK (current_value_cents >= 0),
  annual_rate_bps INT CHECK (annual_rate_bps IS NULL OR annual_rate_bps >= 0),
  start_date DATE,
  maturity_date DATE,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'matured', 'redeemed')),
  last_calibrated_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted BOOLEAN NOT NULL DEFAULT false,
  CONSTRAINT chk_wealth_holdings_dates CHECK (
    maturity_date IS NULL OR start_date IS NULL OR maturity_date >= start_date
  )
);

CREATE INDEX IF NOT EXISTS idx_wealth_holdings_user_account_active
  ON public.wealth_holdings (user_id, account_id, is_deleted, status);

CREATE INDEX IF NOT EXISTS idx_wealth_holdings_user_maturity_active
  ON public.wealth_holdings (user_id, maturity_date)
  WHERE is_deleted = false AND status IN ('active', 'matured');

-- 2.5 asset_snapshots
CREATE TABLE IF NOT EXISTS public.asset_snapshots (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  snapshot_date DATE NOT NULL,
  total_assets_cents BIGINT NOT NULL,
  total_liabilities_cents BIGINT NOT NULL,
  net_worth_cents BIGINT NOT NULL,
  liquid_assets_cents BIGINT NOT NULL,
  wealth_assets_cents BIGINT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, snapshot_date)
);

CREATE INDEX IF NOT EXISTS idx_asset_snapshots_user_date
  ON public.asset_snapshots (user_id, snapshot_date DESC);

-- Attach updated_at triggers idempotently
DROP TRIGGER IF EXISTS trg_categories_updated_at ON public.categories;
CREATE TRIGGER trg_categories_updated_at
  BEFORE UPDATE ON public.categories
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_accounts_updated_at ON public.accounts;
CREATE TRIGGER trg_accounts_updated_at
  BEFORE UPDATE ON public.accounts
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_transactions_updated_at ON public.transactions;
CREATE TRIGGER trg_transactions_updated_at
  BEFORE UPDATE ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_wealth_holdings_updated_at ON public.wealth_holdings;
CREATE TRIGGER trg_wealth_holdings_updated_at
  BEFORE UPDATE ON public.wealth_holdings
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_asset_snapshots_updated_at ON public.asset_snapshots;
CREATE TRIGGER trg_asset_snapshots_updated_at
  BEFORE UPDATE ON public.asset_snapshots
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 3. Row Level Security (RLS)
-- ----------------------------------------------------------------------------

ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wealth_holdings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.asset_snapshots ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
  v_table TEXT;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'categories',
    'accounts',
    'transactions',
    'wealth_holdings',
    'asset_snapshots'
  ]
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', v_table || '_select_own', v_table);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', v_table || '_insert_own', v_table);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', v_table || '_update_own', v_table);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', v_table || '_delete_own', v_table);

    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (auth.uid() = user_id)',
      v_table || '_select_own', v_table
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id)',
      v_table || '_insert_own', v_table
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id)',
      v_table || '_update_own', v_table
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR DELETE TO authenticated USING (auth.uid() = user_id)',
      v_table || '_delete_own', v_table
    );
  END LOOP;
END;
$$;

-- ----------------------------------------------------------------------------
-- 4. Realtime publication (idempotent)
-- ----------------------------------------------------------------------------

DO $$
DECLARE
  v_table TEXT;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'accounts',
    'transactions',
    'wealth_holdings',
    'asset_snapshots',
    'categories'
  ]
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = v_table
    ) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', v_table);
    END IF;
  END LOOP;
END;
$$;

-- ----------------------------------------------------------------------------
-- 5. Internal accounting helpers (SECURITY INVOKER)
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public._require_auth_user()
RETURNS UUID
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '28000';
  END IF;
  RETURN v_user_id;
END;
$$;

-- Applies or reverses a single leg's effect on accounts.balance_cents.
-- Unified sign rule (liability stores POSITIVE amount owed):
--   asset outflow (from_account): asset balance -= amount; liability balance += amount
--   asset inflow  (to_account):   asset balance += amount; liability balance -= amount
-- Passing p_reverse = true negates the effect (used by edit/soft-delete RPCs).
CREATE OR REPLACE FUNCTION public._apply_account_effect(
  p_user_id UUID,
  p_account_id UUID,
  p_is_outflow BOOLEAN,
  p_amount_cents BIGINT,
  p_reverse BOOLEAN DEFAULT false
)
RETURNS VOID
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_account public.accounts%ROWTYPE;
  v_net_worth_delta BIGINT;
BEGIN
  IF p_account_id IS NULL OR p_amount_cents IS NULL OR p_amount_cents <= 0 THEN
    RAISE EXCEPTION 'Invalid account or amount for balance update';
  END IF;

  SELECT *
  INTO v_account
  FROM public.accounts
  WHERE id = p_account_id
    AND user_id = p_user_id
    AND is_deleted = false
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Account not found or deleted: %', p_account_id;
  END IF;

  v_net_worth_delta := CASE WHEN p_is_outflow THEN -p_amount_cents ELSE p_amount_cents END;
  IF p_reverse THEN
    v_net_worth_delta := -v_net_worth_delta;
  END IF;

  IF v_account.type = 'liability' THEN
    UPDATE public.accounts
    SET balance_cents = balance_cents - v_net_worth_delta
    WHERE id = p_account_id AND user_id = p_user_id;
  ELSE
    UPDATE public.accounts
    SET balance_cents = balance_cents + v_net_worth_delta
    WHERE id = p_account_id AND user_id = p_user_id;
  END IF;
END;
$$;

-- Keeps fixed_deposit / wealth_product account balance_cents strictly equal to
-- SUM(current_value_cents) of its active or matured (unredeemed) wealth_holdings rows.
CREATE OR REPLACE FUNCTION public._sync_wealth_account_balance(
  p_user_id UUID,
  p_account_id UUID
)
RETURNS BIGINT
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_account_type TEXT;
  v_total_cents BIGINT;
BEGIN
  SELECT type
  INTO v_account_type
  FROM public.accounts
  WHERE id = p_account_id
    AND user_id = p_user_id
    AND is_deleted = false
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Account not found or deleted: %', p_account_id;
  END IF;

  IF v_account_type NOT IN ('fixed_deposit', 'wealth_product') THEN
    RAISE EXCEPTION 'Account % is not a deposit/wealth account', p_account_id;
  END IF;

  SELECT COALESCE(SUM(current_value_cents), 0)
  INTO v_total_cents
  FROM public.wealth_holdings
  WHERE user_id = p_user_id
    AND account_id = p_account_id
    AND is_deleted = false
    AND status IN ('active', 'matured');

  UPDATE public.accounts
  SET balance_cents = v_total_cents
  WHERE id = p_account_id AND user_id = p_user_id;

  RETURN v_total_cents;
END;
$$;

-- Rejects direct transaction mutations targeting wealth-managed accounts so
-- accounts.balance_cents can never drift away from wealth_holdings.
CREATE OR REPLACE FUNCTION public._assert_non_wealth_account(
  p_user_id UUID,
  p_account_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_account_type TEXT;
BEGIN
  IF p_account_id IS NULL THEN
    RETURN;
  END IF;

  SELECT type
  INTO v_account_type
  FROM public.accounts
  WHERE id = p_account_id
    AND user_id = p_user_id
    AND is_deleted = false;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Account not found or deleted: %', p_account_id;
  END IF;

  IF v_account_type IN ('fixed_deposit', 'wealth_product') THEN
    RAISE EXCEPTION '定存/理财账户（%）余额由持仓自动维护，请前往「理财」页操作买入、赎回或批量校准', p_account_id;
  END IF;
END;
$$;

-- ----------------------------------------------------------------------------
-- 6. Default category seeding RPC
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.seed_default_categories()
RETURNS INT
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_inserted INT := 0;
BEGIN
  IF EXISTS (SELECT 1 FROM public.categories WHERE user_id = v_user_id) THEN
    RETURN 0;
  END IF;

  INSERT INTO public.categories (user_id, name, type, icon, sort_order)
  SELECT v_user_id, t.name, t.type, NULL, t.sort_order
  FROM (VALUES
    ('餐饮', 'expense', 0),
    ('交通', 'expense', 1),
    ('购物', 'expense', 2),
    ('娱乐', 'expense', 3),
    ('学习', 'expense', 4),
    ('日用品', 'expense', 5),
    ('医疗', 'expense', 6),
    ('住房', 'expense', 7),
    ('其他', 'expense', 8),
    ('工资', 'income', 0),
    ('兼职', 'income', 1),
    ('奖金', 'income', 2),
    ('报销', 'income', 3),
    ('其他', 'income', 4)
  ) AS t(name, type, sort_order);

  GET DIAGNOSTICS v_inserted = ROW_COUNT;
  RETURN v_inserted;
END;
$$;

-- ----------------------------------------------------------------------------
-- 7. Transaction atomic RPCs (create / transfer / edit / soft-delete)
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.create_transaction(
  p_type TEXT,
  p_amount_cents BIGINT,
  p_occurred_at TIMESTAMPTZ,
  p_category_id UUID DEFAULT NULL,
  p_from_account_id UUID DEFAULT NULL,
  p_to_account_id UUID DEFAULT NULL,
  p_note TEXT DEFAULT NULL
)
RETURNS public.transactions
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_clean_note TEXT := NULLIF(btrim(COALESCE(p_note, '')), '');
  v_category_type TEXT;
  v_row public.transactions%ROWTYPE;
BEGIN
  IF p_amount_cents IS NULL OR p_amount_cents <= 0 THEN
    RAISE EXCEPTION 'amount_cents must be greater than 0';
  END IF;

  IF p_type NOT IN ('expense', 'income', 'transfer') THEN
    RAISE EXCEPTION 'Use calibrate_wealth_holdings RPC for valuation_adjust records';
  END IF;

  IF p_type IN ('expense', 'income') THEN
    IF p_category_id IS NULL THEN
      RAISE EXCEPTION 'category_id is required for %', p_type;
    END IF;
    SELECT type INTO v_category_type
    FROM public.categories
    WHERE id = p_category_id
      AND user_id = v_user_id
      AND is_deleted = false;
    IF NOT FOUND OR v_category_type <> p_type THEN
      RAISE EXCEPTION 'Invalid or mismatched category for %', p_type;
    END IF;
  END IF;

  IF p_type = 'expense' THEN
    IF p_from_account_id IS NULL OR p_to_account_id IS NOT NULL THEN
      RAISE EXCEPTION 'expense requires from_account_id only';
    END IF;
    PERFORM public._assert_non_wealth_account(v_user_id, p_from_account_id);
    PERFORM public._apply_account_effect(v_user_id, p_from_account_id, true, p_amount_cents, false);
  ELSIF p_type = 'income' THEN
    IF p_to_account_id IS NULL OR p_from_account_id IS NOT NULL THEN
      RAISE EXCEPTION 'income requires to_account_id only';
    END IF;
    PERFORM public._assert_non_wealth_account(v_user_id, p_to_account_id);
    PERFORM public._apply_account_effect(v_user_id, p_to_account_id, false, p_amount_cents, false);
  ELSIF p_type = 'transfer' THEN
    IF p_category_id IS NOT NULL THEN
      RAISE EXCEPTION 'transfer must not have category_id';
    END IF;
    IF p_from_account_id IS NULL OR p_to_account_id IS NULL OR p_from_account_id = p_to_account_id THEN
      RAISE EXCEPTION 'transfer requires two distinct accounts';
    END IF;
    PERFORM public._assert_non_wealth_account(v_user_id, p_from_account_id);
    PERFORM public._assert_non_wealth_account(v_user_id, p_to_account_id);
    -- Lock in deterministic UUID order to prevent deadlocks.
    IF p_from_account_id < p_to_account_id THEN
      PERFORM public._apply_account_effect(v_user_id, p_from_account_id, true, p_amount_cents, false);
      PERFORM public._apply_account_effect(v_user_id, p_to_account_id, false, p_amount_cents, false);
    ELSE
      PERFORM public._apply_account_effect(v_user_id, p_to_account_id, false, p_amount_cents, false);
      PERFORM public._apply_account_effect(v_user_id, p_from_account_id, true, p_amount_cents, false);
    END IF;
  END IF;

  INSERT INTO public.transactions (
    user_id, type, category_id, from_account_id, to_account_id,
    amount_cents, direction, note, occurred_at
  ) VALUES (
    v_user_id, p_type, p_category_id, p_from_account_id, p_to_account_id,
    p_amount_cents, NULL, v_clean_note, p_occurred_at
  )
  RETURNING * INTO v_row;

  RETURN v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_transfer(
  p_from_account_id UUID,
  p_to_account_id UUID,
  p_amount_cents BIGINT,
  p_occurred_at TIMESTAMPTZ,
  p_note TEXT DEFAULT NULL
)
RETURNS public.transactions
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  RETURN public.create_transaction(
    p_type := 'transfer',
    p_amount_cents := p_amount_cents,
    p_occurred_at := p_occurred_at,
    p_category_id := NULL,
    p_from_account_id := p_from_account_id,
    p_to_account_id := p_to_account_id,
    p_note := p_note
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.update_transaction(
  p_transaction_id UUID,
  p_type TEXT,
  p_amount_cents BIGINT,
  p_occurred_at TIMESTAMPTZ,
  p_category_id UUID DEFAULT NULL,
  p_from_account_id UUID DEFAULT NULL,
  p_to_account_id UUID DEFAULT NULL,
  p_note TEXT DEFAULT NULL
)
RETURNS public.transactions
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_clean_note TEXT := NULLIF(btrim(COALESCE(p_note, '')), '');
  v_old public.transactions%ROWTYPE;
  v_updated public.transactions%ROWTYPE;
  v_category_type TEXT;
BEGIN
  IF p_amount_cents IS NULL OR p_amount_cents <= 0 THEN
    RAISE EXCEPTION 'amount_cents must be greater than 0';
  END IF;

  IF p_type NOT IN ('expense', 'income', 'transfer') THEN
    RAISE EXCEPTION 'valuation_adjust records cannot be edited directly';
  END IF;

  SELECT *
  INTO v_old
  FROM public.transactions
  WHERE id = p_transaction_id
    AND user_id = v_user_id
    AND is_deleted = false
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Transaction not found or already deleted';
  END IF;

  IF v_old.type = 'valuation_adjust' THEN
    RAISE EXCEPTION 'valuation_adjust records cannot be edited directly; please recalibrate the holding';
  END IF;

  IF p_type IN ('expense', 'income') THEN
    IF p_category_id IS NULL THEN
      RAISE EXCEPTION 'category_id is required for %', p_type;
    END IF;
    SELECT type INTO v_category_type
    FROM public.categories
    WHERE id = p_category_id
      AND user_id = v_user_id
      AND (is_deleted = false OR id = v_old.category_id);
    IF NOT FOUND OR v_category_type <> p_type THEN
      RAISE EXCEPTION 'Invalid or mismatched category for %', p_type;
    END IF;
  END IF;

  -- Guard both old and new legs against directly modifying wealth-managed accounts.
  PERFORM public._assert_non_wealth_account(v_user_id, v_old.from_account_id);
  PERFORM public._assert_non_wealth_account(v_user_id, v_old.to_account_id);
  PERFORM public._assert_non_wealth_account(v_user_id, p_from_account_id);
  PERFORM public._assert_non_wealth_account(v_user_id, p_to_account_id);

  -- Reverse old balance effects
  IF v_old.from_account_id IS NOT NULL THEN
    PERFORM public._apply_account_effect(v_user_id, v_old.from_account_id, true, v_old.amount_cents, true);
  END IF;
  IF v_old.to_account_id IS NOT NULL THEN
    PERFORM public._apply_account_effect(v_user_id, v_old.to_account_id, false, v_old.amount_cents, true);
  END IF;

  -- Apply new balance effects
  IF p_type = 'expense' THEN
    IF p_from_account_id IS NULL OR p_to_account_id IS NOT NULL THEN
      RAISE EXCEPTION 'expense requires from_account_id only';
    END IF;
    PERFORM public._apply_account_effect(v_user_id, p_from_account_id, true, p_amount_cents, false);
  ELSIF p_type = 'income' THEN
    IF p_to_account_id IS NULL OR p_from_account_id IS NOT NULL THEN
      RAISE EXCEPTION 'income requires to_account_id only';
    END IF;
    PERFORM public._apply_account_effect(v_user_id, p_to_account_id, false, p_amount_cents, false);
  ELSIF p_type = 'transfer' THEN
    IF p_category_id IS NOT NULL THEN
      RAISE EXCEPTION 'transfer must not have category_id';
    END IF;
    IF p_from_account_id IS NULL OR p_to_account_id IS NULL OR p_from_account_id = p_to_account_id THEN
      RAISE EXCEPTION 'transfer requires two distinct accounts';
    END IF;
    PERFORM public._apply_account_effect(v_user_id, p_from_account_id, true, p_amount_cents, false);
    PERFORM public._apply_account_effect(v_user_id, p_to_account_id, false, p_amount_cents, false);
  END IF;

  UPDATE public.transactions
  SET type = p_type,
      category_id = p_category_id,
      from_account_id = p_from_account_id,
      to_account_id = p_to_account_id,
      amount_cents = p_amount_cents,
      direction = NULL,
      note = v_clean_note,
      occurred_at = p_occurred_at
  WHERE id = p_transaction_id AND user_id = v_user_id
  RETURNING * INTO v_updated;

  RETURN v_updated;
END;
$$;

CREATE OR REPLACE FUNCTION public.soft_delete_transaction(
  p_transaction_id UUID
)
RETURNS public.transactions
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_old public.transactions%ROWTYPE;
  v_deleted public.transactions%ROWTYPE;
BEGIN
  SELECT *
  INTO v_old
  FROM public.transactions
  WHERE id = p_transaction_id
    AND user_id = v_user_id
    AND is_deleted = false
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Transaction not found or already deleted';
  END IF;

  IF v_old.type = 'valuation_adjust' THEN
    RAISE EXCEPTION 'valuation_adjust records cannot be deleted directly; please recalibrate the holding';
  END IF;

  PERFORM public._assert_non_wealth_account(v_user_id, v_old.from_account_id);
  PERFORM public._assert_non_wealth_account(v_user_id, v_old.to_account_id);

  IF v_old.from_account_id IS NOT NULL THEN
    PERFORM public._apply_account_effect(v_user_id, v_old.from_account_id, true, v_old.amount_cents, true);
  END IF;
  IF v_old.to_account_id IS NOT NULL THEN
    PERFORM public._apply_account_effect(v_user_id, v_old.to_account_id, false, v_old.amount_cents, true);
  END IF;

  UPDATE public.transactions
  SET is_deleted = true
  WHERE id = p_transaction_id AND user_id = v_user_id
  RETURNING * INTO v_deleted;

  RETURN v_deleted;
END;
$$;

-- ----------------------------------------------------------------------------
-- 8. Wealth holdings & batch calibration RPCs
--    Ensures fixed_deposit/wealth_product accounts.balance_cents is always
--    derived from SUM(active wealth_holdings.current_value_cents).
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.upsert_wealth_holding(
  p_account_id UUID,
  p_product_name TEXT,
  p_product_type TEXT,
  p_principal_cents BIGINT,
  p_current_value_cents BIGINT,
  p_holding_id UUID DEFAULT NULL,
  p_annual_rate_bps INT DEFAULT NULL,
  p_start_date DATE DEFAULT NULL,
  p_maturity_date DATE DEFAULT NULL,
  p_status TEXT DEFAULT 'active',
  p_funding_account_id UUID DEFAULT NULL,
  p_occurred_at TIMESTAMPTZ DEFAULT now()
)
RETURNS public.wealth_holdings
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_account_type TEXT;
  v_old_account_id UUID;
  v_row public.wealth_holdings%ROWTYPE;
BEGIN
  IF p_principal_cents < 0 OR p_current_value_cents < 0 THEN
    RAISE EXCEPTION 'principal_cents and current_value_cents must be >= 0';
  END IF;

  SELECT type INTO v_account_type
  FROM public.accounts
  WHERE id = p_account_id
    AND user_id = v_user_id
    AND is_deleted = false;

  IF NOT FOUND OR v_account_type NOT IN ('fixed_deposit', 'wealth_product') THEN
    RAISE EXCEPTION 'Target account must be an active fixed_deposit or wealth_product account';
  END IF;

  IF p_holding_id IS NULL THEN
    INSERT INTO public.wealth_holdings (
      user_id, account_id, product_name, product_type,
      principal_cents, current_value_cents, annual_rate_bps,
      start_date, maturity_date, status, last_calibrated_at
    ) VALUES (
      v_user_id, p_account_id, btrim(p_product_name), p_product_type,
      p_principal_cents, p_current_value_cents, p_annual_rate_bps,
      p_start_date, p_maturity_date, p_status, p_occurred_at
    )
    RETURNING * INTO v_row;

    -- Optional atomic funding transfer from a checking/cash account.
    IF p_funding_account_id IS NOT NULL AND p_principal_cents > 0 THEN
      IF p_funding_account_id = p_account_id THEN
        RAISE EXCEPTION 'funding account must differ from wealth account';
      END IF;
      PERFORM public._apply_account_effect(v_user_id, p_funding_account_id, true, p_principal_cents, false);
      INSERT INTO public.transactions (
        user_id, type, category_id, from_account_id, to_account_id,
        amount_cents, direction, note, occurred_at
      ) VALUES (
        v_user_id, 'transfer', NULL, p_funding_account_id, p_account_id,
        p_principal_cents, NULL, '买入 ' || btrim(p_product_name), p_occurred_at
      );
    END IF;
  ELSE
    SELECT account_id INTO v_old_account_id
    FROM public.wealth_holdings
    WHERE id = p_holding_id
      AND user_id = v_user_id
      AND is_deleted = false
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Wealth holding not found or deleted';
    END IF;

    UPDATE public.wealth_holdings
    SET account_id = p_account_id,
        product_name = btrim(p_product_name),
        product_type = p_product_type,
        principal_cents = p_principal_cents,
        current_value_cents = p_current_value_cents,
        annual_rate_bps = p_annual_rate_bps,
        start_date = p_start_date,
        maturity_date = p_maturity_date,
        status = p_status
    WHERE id = p_holding_id AND user_id = v_user_id
    RETURNING * INTO v_row;

    IF v_old_account_id <> p_account_id THEN
      PERFORM public._sync_wealth_account_balance(v_user_id, v_old_account_id);
    END IF;
  END IF;

  PERFORM public._sync_wealth_account_balance(v_user_id, p_account_id);
  RETURN v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.redeem_wealth_holding(
  p_holding_id UUID,
  p_redeemed_value_cents BIGINT,
  p_target_account_id UUID,
  p_occurred_at TIMESTAMPTZ DEFAULT now(),
  p_note TEXT DEFAULT NULL
)
RETURNS public.wealth_holdings
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_holding public.wealth_holdings%ROWTYPE;
  v_target_account_type TEXT;
  v_delta BIGINT;
  v_label TEXT;
BEGIN
  IF p_redeemed_value_cents < 0 THEN
    RAISE EXCEPTION 'redeemed_value_cents must be >= 0';
  END IF;

  SELECT *
  INTO v_holding
  FROM public.wealth_holdings
  WHERE id = p_holding_id
    AND user_id = v_user_id
    AND is_deleted = false
  FOR UPDATE;

  IF NOT FOUND OR v_holding.status NOT IN ('active', 'matured') THEN
    RAISE EXCEPTION 'Active or matured wealth holding not found';
  END IF;

  IF p_target_account_id = v_holding.account_id THEN
    RAISE EXCEPTION 'target account must differ from holding account';
  END IF;

  SELECT type
  INTO v_target_account_type
  FROM public.accounts
  WHERE id = p_target_account_id
    AND user_id = v_user_id
    AND is_deleted = false;

  IF NOT FOUND OR v_target_account_type NOT IN ('cash_checking', 'liability') THEN
    RAISE EXCEPTION 'Target account must be an active cash_checking or liability account';
  END IF;

  v_label := COALESCE(NULLIF(btrim(COALESCE(p_note, '')), ''), '赎回 ' || v_holding.product_name);
  v_delta := p_redeemed_value_cents - v_holding.current_value_cents;

  -- Record gain/loss before redemption transfer when final proceeds differ from book value.
  IF v_delta > 0 THEN
    INSERT INTO public.transactions (
      user_id, type, category_id, from_account_id, to_account_id,
      amount_cents, direction, note, occurred_at
    ) VALUES (
      v_user_id, 'valuation_adjust', NULL, NULL, v_holding.account_id,
      v_delta, 'gain', v_label || '（赎回差额）', p_occurred_at
    );
  ELSIF v_delta < 0 THEN
    INSERT INTO public.transactions (
      user_id, type, category_id, from_account_id, to_account_id,
      amount_cents, direction, note, occurred_at
    ) VALUES (
      v_user_id, 'valuation_adjust', NULL, v_holding.account_id, NULL,
      abs(v_delta), 'loss', v_label || '（赎回差额）', p_occurred_at
    );
  END IF;

  UPDATE public.wealth_holdings
  SET status = 'redeemed',
      current_value_cents = p_redeemed_value_cents,
      last_calibrated_at = p_occurred_at
  WHERE id = p_holding_id AND user_id = v_user_id
  RETURNING * INTO v_holding;

  IF p_redeemed_value_cents > 0 THEN
    PERFORM public._apply_account_effect(v_user_id, p_target_account_id, false, p_redeemed_value_cents, false);
    INSERT INTO public.transactions (
      user_id, type, category_id, from_account_id, to_account_id,
      amount_cents, direction, note, occurred_at
    ) VALUES (
      v_user_id, 'transfer', NULL, v_holding.account_id, p_target_account_id,
      p_redeemed_value_cents, NULL, v_label, p_occurred_at
    );
  END IF;

  PERFORM public._sync_wealth_account_balance(v_user_id, v_holding.account_id);
  RETURN v_holding;
END;
$$;

-- Batch calibrate active or matured (unredeemed) wealth holdings.
-- Input p_items JSONB: [{"holding_id": "uuid", "new_value_cents": 123456, "note": "optional"}]
-- When deltaCents == 0: updates last_calibrated_at ONLY and inserts NO valuation_adjust row.
CREATE OR REPLACE FUNCTION public.calibrate_wealth_holdings(
  p_items JSONB,
  p_occurred_at TIMESTAMPTZ DEFAULT now()
)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_item JSONB;
  v_holding_id UUID;
  v_new_value BIGINT;
  v_note TEXT;
  v_holding public.wealth_holdings%ROWTYPE;
  v_delta BIGINT;
  v_affected_accounts UUID[] := ARRAY[]::UUID[];
  v_account_id UUID;
  v_calibrated_count INT := 0;
  v_adjusted_count INT := 0;
BEGIN
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'p_items must be a JSON array';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items)
  LOOP
    v_holding_id := (v_item ->> 'holding_id')::UUID;
    v_new_value := (v_item ->> 'new_value_cents')::BIGINT;
    v_note := NULLIF(btrim(COALESCE(v_item ->> 'note', '')), '');

    IF v_new_value IS NULL OR v_new_value < 0 THEN
      RAISE EXCEPTION 'new_value_cents must be >= 0 for holding %', v_holding_id;
    END IF;

    SELECT *
    INTO v_holding
    FROM public.wealth_holdings
    WHERE id = v_holding_id
      AND user_id = v_user_id
      AND is_deleted = false
      AND status IN ('active', 'matured')
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Active or matured holding not found: %', v_holding_id;
    END IF;

    v_delta := v_new_value - v_holding.current_value_cents;

    UPDATE public.wealth_holdings
    SET current_value_cents = v_new_value,
        last_calibrated_at = p_occurred_at
    WHERE id = v_holding_id AND user_id = v_user_id;

    v_calibrated_count := v_calibrated_count + 1;

    -- Strictly skip inserting a transaction when delta == 0 (CHECK amount_cents > 0).
    IF v_delta > 0 THEN
      INSERT INTO public.transactions (
        user_id, type, category_id, from_account_id, to_account_id,
        amount_cents, direction, note, occurred_at
      ) VALUES (
        v_user_id, 'valuation_adjust', NULL, NULL, v_holding.account_id,
        v_delta, 'gain', COALESCE(v_note, '市值校准：' || v_holding.product_name), p_occurred_at
      );
      v_adjusted_count := v_adjusted_count + 1;
    ELSIF v_delta < 0 THEN
      INSERT INTO public.transactions (
        user_id, type, category_id, from_account_id, to_account_id,
        amount_cents, direction, note, occurred_at
      ) VALUES (
        v_user_id, 'valuation_adjust', NULL, v_holding.account_id, NULL,
        abs(v_delta), 'loss', COALESCE(v_note, '市值校准：' || v_holding.product_name), p_occurred_at
      );
      v_adjusted_count := v_adjusted_count + 1;
    END IF;

    IF NOT (v_holding.account_id = ANY (v_affected_accounts)) THEN
      v_affected_accounts := array_append(v_affected_accounts, v_holding.account_id);
    END IF;
  END LOOP;

  -- Synchronize every affected account balance_cents strictly from active/matured holdings.
  FOREACH v_account_id IN ARRAY v_affected_accounts
  LOOP
    PERFORM public._sync_wealth_account_balance(v_user_id, v_account_id);
  END LOOP;

  RETURN jsonb_build_object(
    'calibrated_count', v_calibrated_count,
    'adjusted_count', v_adjusted_count,
    'affected_accounts', v_affected_accounts
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.soft_delete_wealth_holding(
  p_holding_id UUID
)
RETURNS public.wealth_holdings
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_deleted public.wealth_holdings%ROWTYPE;
BEGIN
  UPDATE public.wealth_holdings
  SET is_deleted = true
  WHERE id = p_holding_id
    AND user_id = v_user_id
    AND is_deleted = false
  RETURNING * INTO v_deleted;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Wealth holding not found or already deleted';
  END IF;

  PERFORM public._sync_wealth_account_balance(v_user_id, v_deleted.account_id);
  RETURN v_deleted;
END;
$$;

-- ----------------------------------------------------------------------------
-- 9. Legacy JSON backup incremental migration RPC (ready for Phase 2)
--
-- Client-side deterministic UUID v5 seed convention (NO exported_at!):
--   category id:    user_id || ':category:' || legacy_id
--   transaction id: user_id || ':tx:' || legacy_id || ':' || created_at
--
-- Deduplication & balance rules:
--   - Active categories reuse any existing active (user_id, type, btrim(name))
--     category to prevent duplicating seeded defaults.
--   - Transactions insert with ON CONFLICT (id) DO NOTHING (idempotent).
--   - Default account balance is NOT modified unless p_recalculate_balance = true;
--     when enabled, only NEWLY inserted non-deleted rows adjust balance.
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.import_legacy_backup(
  p_categories JSONB,
  p_transactions JSONB,
  p_default_account_id UUID DEFAULT NULL,
  p_recalculate_balance BOOLEAN DEFAULT false
)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_cat JSONB;
  v_tx JSONB;
  v_legacy_id TEXT;
  v_cat_id UUID;
  v_existing_cat_id UUID;
  v_cat_name TEXT;
  v_cat_type TEXT;
  v_cat_is_deleted BOOLEAN;
  v_cat_map JSONB := '{}'::JSONB;
  v_tx_id UUID;
  v_tx_type TEXT;
  v_tx_cat_uuid UUID;
  v_tx_amount BIGINT;
  v_tx_is_deleted BOOLEAN;
  v_tx_created_at TIMESTAMPTZ;
  v_tx_updated_at TIMESTAMPTZ;
  v_tx_occurred_at TIMESTAMPTZ;
  v_cat_inserted INT := 0;
  v_cat_reused INT := 0;
  v_tx_inserted INT := 0;
  v_tx_skipped INT := 0;
  v_row_count INT := 0;
  v_balance_delta BIGINT := 0;
  v_account_type TEXT;
BEGIN
  IF p_categories IS NULL OR jsonb_typeof(p_categories) <> 'array' THEN
    RAISE EXCEPTION 'p_categories must be a JSON array';
  END IF;
  IF p_transactions IS NULL OR jsonb_typeof(p_transactions) <> 'array' THEN
    RAISE EXCEPTION 'p_transactions must be a JSON array';
  END IF;

  IF jsonb_array_length(p_transactions) > 0 THEN
    IF p_default_account_id IS NULL THEN
      RAISE EXCEPTION 'p_default_account_id is required when importing transactions';
    END IF;
    SELECT type INTO v_account_type
    FROM public.accounts
    WHERE id = p_default_account_id
      AND user_id = v_user_id
      AND is_deleted = false
    FOR UPDATE;
    IF NOT FOUND OR v_account_type <> 'cash_checking' THEN
      RAISE EXCEPTION 'default account must be an active cash_checking account';
    END IF;
  END IF;

  FOR v_cat IN SELECT value FROM jsonb_array_elements(p_categories)
  LOOP
    v_legacy_id := v_cat ->> 'legacy_id';
    v_cat_id := (v_cat ->> 'id')::UUID;
    v_cat_name := btrim(v_cat ->> 'name');
    v_cat_type := v_cat ->> 'type';
    v_cat_is_deleted := COALESCE((v_cat ->> 'is_deleted')::BOOLEAN, false);

    IF NOT v_cat_is_deleted THEN
      SELECT id INTO v_existing_cat_id
      FROM public.categories
      WHERE user_id = v_user_id
        AND type = v_cat_type
        AND btrim(name) = v_cat_name
        AND is_deleted = false
      LIMIT 1;
    ELSE
      v_existing_cat_id := NULL;
    END IF;

    IF v_existing_cat_id IS NOT NULL THEN
      v_cat_map := jsonb_set(v_cat_map, ARRAY[v_legacy_id], to_jsonb(v_existing_cat_id::TEXT));
      v_cat_reused := v_cat_reused + 1;
    ELSE
      INSERT INTO public.categories (
        id, user_id, name, type, icon, sort_order, is_deleted, created_at, updated_at
      ) VALUES (
        v_cat_id,
        v_user_id,
        v_cat_name,
        v_cat_type,
        NULLIF(v_cat ->> 'icon', ''),
        COALESCE((v_cat ->> 'sort_order')::INT, 0),
        v_cat_is_deleted,
        (v_cat ->> 'created_at')::TIMESTAMPTZ,
        COALESCE((v_cat ->> 'updated_at')::TIMESTAMPTZ, (v_cat ->> 'created_at')::TIMESTAMPTZ)
      )
      ON CONFLICT (id) DO NOTHING;

      GET DIAGNOSTICS v_row_count = ROW_COUNT;
      IF v_row_count > 0 THEN
        v_cat_inserted := v_cat_inserted + 1;
      ELSE
        v_cat_reused := v_cat_reused + 1;
      END IF;
      v_cat_map := jsonb_set(v_cat_map, ARRAY[v_legacy_id], to_jsonb(v_cat_id::TEXT));
    END IF;
  END LOOP;

  FOR v_tx IN SELECT value FROM jsonb_array_elements(p_transactions)
  LOOP
    v_tx_id := (v_tx ->> 'id')::UUID;
    v_tx_type := v_tx ->> 'type';
    v_legacy_id := v_tx ->> 'legacy_category_id';
    v_tx_cat_uuid := (v_cat_map ->> v_legacy_id)::UUID;
    v_tx_amount := (v_tx ->> 'amount_cents')::BIGINT;
    v_tx_is_deleted := COALESCE((v_tx ->> 'is_deleted')::BOOLEAN, false);
    v_tx_occurred_at := (v_tx ->> 'occurred_at')::TIMESTAMPTZ;
    v_tx_created_at := (v_tx ->> 'created_at')::TIMESTAMPTZ;
    v_tx_updated_at := (v_tx ->> 'updated_at')::TIMESTAMPTZ;

    IF v_tx_type NOT IN ('income', 'expense') THEN
      RAISE EXCEPTION 'Legacy import supports only income/expense transactions';
    END IF;
    IF v_tx_cat_uuid IS NULL THEN
      RAISE EXCEPTION 'Missing mapped category for legacy_category_id %', v_legacy_id;
    END IF;

    INSERT INTO public.transactions (
      id, user_id, type, category_id, from_account_id, to_account_id,
      amount_cents, direction, note, occurred_at, created_at, updated_at, is_deleted
    ) VALUES (
      v_tx_id,
      v_user_id,
      v_tx_type,
      v_tx_cat_uuid,
      CASE WHEN v_tx_type = 'expense' THEN p_default_account_id ELSE NULL END,
      CASE WHEN v_tx_type = 'income' THEN p_default_account_id ELSE NULL END,
      v_tx_amount,
      NULL,
      NULLIF(btrim(COALESCE(v_tx ->> 'note', '')), ''),
      v_tx_occurred_at,
      v_tx_created_at,
      v_tx_updated_at,
      v_tx_is_deleted
    )
    ON CONFLICT (id) DO NOTHING;

    GET DIAGNOSTICS v_row_count = ROW_COUNT;
    IF v_row_count > 0 THEN
      v_tx_inserted := v_tx_inserted + 1;
      IF p_recalculate_balance AND NOT v_tx_is_deleted THEN
        IF v_tx_type = 'income' THEN
          v_balance_delta := v_balance_delta + v_tx_amount;
        ELSE
          v_balance_delta := v_balance_delta - v_tx_amount;
        END IF;
      END IF;
    ELSE
      v_tx_skipped := v_tx_skipped + 1;
    END IF;
  END LOOP;

  IF p_recalculate_balance AND v_balance_delta <> 0 THEN
    UPDATE public.accounts
    SET balance_cents = balance_cents + v_balance_delta
    WHERE id = p_default_account_id AND user_id = v_user_id;
  END IF;

  RETURN jsonb_build_object(
    'categories_inserted', v_cat_inserted,
    'categories_reused', v_cat_reused,
    'transactions_inserted', v_tx_inserted,
    'transactions_skipped', v_tx_skipped,
    'balance_delta_cents', v_balance_delta
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 10. Daily asset snapshots (anti-double-counting strictly enforced)
--     total_assets_cents = SUM(accounts.balance_cents) where type <> 'liability'
--     (NEVER adds wealth_holdings separately!)
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public._upsert_user_asset_snapshot(
  p_user_id UUID,
  p_snapshot_date DATE
)
RETURNS public.asset_snapshots
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_total_assets BIGINT := 0;
  v_total_liabilities BIGINT := 0;
  v_liquid_assets BIGINT := 0;
  v_wealth_assets BIGINT := 0;
  v_row public.asset_snapshots%ROWTYPE;
BEGIN
  SELECT
    COALESCE(SUM(CASE WHEN type <> 'liability' THEN balance_cents ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN type = 'liability' THEN balance_cents ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN type <> 'liability' AND is_liquid THEN balance_cents ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN type IN ('fixed_deposit', 'wealth_product') THEN balance_cents ELSE 0 END), 0)
  INTO
    v_total_assets,
    v_total_liabilities,
    v_liquid_assets,
    v_wealth_assets
  FROM public.accounts
  WHERE user_id = p_user_id
    AND is_deleted = false;

  INSERT INTO public.asset_snapshots (
    user_id, snapshot_date,
    total_assets_cents, total_liabilities_cents, net_worth_cents,
    liquid_assets_cents, wealth_assets_cents
  ) VALUES (
    p_user_id, p_snapshot_date,
    v_total_assets, v_total_liabilities, v_total_assets - v_total_liabilities,
    v_liquid_assets, v_wealth_assets
  )
  ON CONFLICT (user_id, snapshot_date) DO UPDATE
  SET total_assets_cents = EXCLUDED.total_assets_cents,
      total_liabilities_cents = EXCLUDED.total_liabilities_cents,
      net_worth_cents = EXCLUDED.net_worth_cents,
      liquid_assets_cents = EXCLUDED.liquid_assets_cents,
      wealth_assets_cents = EXCLUDED.wealth_assets_cents,
      updated_at = now()
  RETURNING * INTO v_row;

  RETURN v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.record_daily_asset_snapshot(
  p_snapshot_date DATE DEFAULT NULL
)
RETURNS public.asset_snapshots
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := public._require_auth_user();
  v_date DATE := COALESCE(p_snapshot_date, (now() AT TIME ZONE 'Asia/Shanghai')::DATE);
BEGIN
  RETURN public._upsert_user_asset_snapshot(v_user_id, v_date);
END;
$$;

-- Scheduled / GitHub Actions entrypoint (must be called with service_role key only).
CREATE OR REPLACE FUNCTION public.record_all_users_daily_asset_snapshots(
  p_snapshot_date DATE DEFAULT NULL
)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_date DATE := COALESCE(p_snapshot_date, (now() AT TIME ZONE 'Asia/Shanghai')::DATE);
  v_user_id UUID;
  v_count INT := 0;
BEGIN
  FOR v_user_id IN
    SELECT DISTINCT user_id FROM public.accounts WHERE is_deleted = false
  LOOP
    PERFORM public._upsert_user_asset_snapshot(v_user_id, v_date);
    v_count := v_count + 1;
  END LOOP;
  RETURN v_count;
END;
$$;

-- ----------------------------------------------------------------------------
-- 11. Function execute grants
-- ----------------------------------------------------------------------------

REVOKE ALL ON FUNCTION public._require_auth_user() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public._apply_account_effect(UUID, UUID, BOOLEAN, BIGINT, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public._sync_wealth_account_balance(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public._assert_non_wealth_account(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public._upsert_user_asset_snapshot(UUID, DATE) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.seed_default_categories() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_transaction(TEXT, BIGINT, TIMESTAMPTZ, UUID, UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_transfer(UUID, UUID, BIGINT, TIMESTAMPTZ, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_transaction(UUID, TEXT, BIGINT, TIMESTAMPTZ, UUID, UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.soft_delete_transaction(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.upsert_wealth_holding(UUID, TEXT, TEXT, BIGINT, BIGINT, UUID, INT, DATE, DATE, TEXT, UUID, TIMESTAMPTZ) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.redeem_wealth_holding(UUID, BIGINT, UUID, TIMESTAMPTZ, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.calibrate_wealth_holdings(JSONB, TIMESTAMPTZ) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.soft_delete_wealth_holding(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.import_legacy_backup(JSONB, JSONB, UUID, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_daily_asset_snapshot(DATE) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_all_users_daily_asset_snapshots(DATE) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public._require_auth_user() TO authenticated;
GRANT EXECUTE ON FUNCTION public._apply_account_effect(UUID, UUID, BOOLEAN, BIGINT, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public._sync_wealth_account_balance(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public._assert_non_wealth_account(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public._upsert_user_asset_snapshot(UUID, DATE) TO authenticated;
GRANT EXECUTE ON FUNCTION public.seed_default_categories() TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_transaction(TEXT, BIGINT, TIMESTAMPTZ, UUID, UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_transfer(UUID, UUID, BIGINT, TIMESTAMPTZ, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_transaction(UUID, TEXT, BIGINT, TIMESTAMPTZ, UUID, UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.soft_delete_transaction(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_wealth_holding(UUID, TEXT, TEXT, BIGINT, BIGINT, UUID, INT, DATE, DATE, TEXT, UUID, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.redeem_wealth_holding(UUID, BIGINT, UUID, TIMESTAMPTZ, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.calibrate_wealth_holdings(JSONB, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.soft_delete_wealth_holding(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.import_legacy_backup(JSONB, JSONB, UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_daily_asset_snapshot(DATE) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_all_users_daily_asset_snapshots(DATE) TO service_role;
