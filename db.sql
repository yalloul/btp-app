-- ============================================================
-- Construction Finance ERP - Core Schema (cf)
-- PostgreSQL 13+ recommended
-- ============================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE SCHEMA IF NOT EXISTS cf;
SET search_path TO cf, public;

-- ============================================================
-- ENUMS
-- ============================================================

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'party_type') THEN
    CREATE TYPE party_type AS ENUM ('CLIENT','SUPPLIER','SUBCONTRACTOR','OTHER');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'document_direction') THEN
    CREATE TYPE document_direction AS ENUM ('INCOME','EXPENSE');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'document_status') THEN
    CREATE TYPE document_status AS ENUM ('DRAFT','SENT','APPROVED','REJECTED','CLOSED');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'document_type') THEN
    CREATE TYPE document_type AS ENUM (
      -- Client side (income)
      'CLIENT_DEVIS','CLIENT_BC','CLIENT_INVOICE','CLIENT_SITUATION',
      -- Supplier side (expense)
      'SUPPLIER_DEVIS','SUPPLIER_BC','SUPPLIER_BL','SUPPLIER_INVOICE',
      -- Subcontract side (expense)
      'SUBCON_DEVIS','SUBCON_BC','SUBCON_INVOICE',
      -- Generic
      'CHANGE_ORDER','CREDIT_NOTE'
    );
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'cost_code_category') THEN
    CREATE TYPE cost_code_category AS ENUM ('LABOR','MATERIAL','EQUIPMENT','SUBCON','OVERHEAD','OTHER');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'funding_source') THEN
    CREATE TYPE funding_source AS ENUM ('COMPANY_CAPITAL','BANK_LOAN','ADVANCE_CLIENT','OTHER');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'item_type') THEN
    CREATE TYPE item_type AS ENUM ('MATERIAL','SERVICE','EQUIPMENT');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'payment_method') THEN
    CREATE TYPE payment_method AS ENUM ('BANK','CASH','CHECK','TRANSFER');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'payment_direction') THEN
    CREATE TYPE payment_direction AS ENUM ('IN','OUT');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'employee_status') THEN
    CREATE TYPE employee_status AS ENUM ('ACTIVE','INACTIVE');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'contract_type') THEN
    CREATE TYPE contract_type AS ENUM ('DAILY','MONTHLY','TASK','OTHER');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'timesheet_status') THEN
    CREATE TYPE timesheet_status AS ENUM ('DRAFT','SUBMITTED','APPROVED','REJECTED');
  END IF;
END $$;

-- ============================================================
-- CORE: Companies / Users / Roles
-- ============================================================

CREATE TABLE IF NOT EXISTS companies (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name              text NOT NULL,
  legal_name        text,
  tax_id            text,
  currency_default  text NOT NULL DEFAULT 'MAD',
  created_at        timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS app_users (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id   uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  full_name    text NOT NULL,
  email        text NOT NULL,
  status       text NOT NULL DEFAULT 'ACTIVE',
  created_at   timestamptz NOT NULL DEFAULT now(),
  UNIQUE(company_id, email)
);

CREATE TABLE IF NOT EXISTS roles (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  name        text NOT NULL,
  UNIQUE(company_id, name)
);

CREATE TABLE IF NOT EXISTS user_roles (
  user_id uuid NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
  role_id uuid NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
  PRIMARY KEY (user_id, role_id)
);

-- ============================================================
-- PARTIES (Clients / Suppliers / Subcontractors)
-- ============================================================

CREATE TABLE IF NOT EXISTS parties (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  type        party_type NOT NULL,
  name        text NOT NULL,
  tax_id      text,
  phone       text,
  email       text,
  address1    text,
  address2    text,
  city        text,
  country     text DEFAULT 'MA',
  created_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE(company_id, type, name)
);

CREATE TABLE IF NOT EXISTS party_contacts (
  id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  party_id  uuid NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  name      text NOT NULL,
  role      text,
  phone     text,
  email     text
);

-- ============================================================
-- EMPLOYEES / LABOR
-- ============================================================

CREATE TABLE IF NOT EXISTS employees (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id     uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  full_name      text NOT NULL,
  title          text,
  contract_type  contract_type NOT NULL DEFAULT 'OTHER',
  daily_rate     numeric(14,2),
  status         employee_status NOT NULL DEFAULT 'ACTIVE',
  created_at     timestamptz NOT NULL DEFAULT now()
);

-- ============================================================
-- PROJECTS / WBS / COST CODES
-- ============================================================

CREATE TABLE IF NOT EXISTS projects (
  id                       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id               uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  code                     text NOT NULL,
  name                     text NOT NULL,
  client_id                uuid REFERENCES parties(id),
  start_date               date,
  end_date                 date,
  status                   text NOT NULL DEFAULT 'ACTIVE',
  contract_value_estimated numeric(14,2),
  description              text,
  created_at               timestamptz NOT NULL DEFAULT now(),
  UNIQUE(company_id, code)
);

CREATE TABLE IF NOT EXISTS project_phases (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id  uuid NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  parent_id   uuid REFERENCES project_phases(id) ON DELETE SET NULL,
  code        text NOT NULL,
  name        text NOT NULL,
  order_index int NOT NULL DEFAULT 0,
  UNIQUE(project_id, code)
);

CREATE TABLE IF NOT EXISTS cost_codes (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  code        text NOT NULL,
  name        text NOT NULL,
  category    cost_code_category NOT NULL DEFAULT 'OTHER',
  UNIQUE(company_id, code)
);

CREATE TABLE IF NOT EXISTS project_cost_codes (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id   uuid NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  phase_id     uuid REFERENCES project_phases(id) ON DELETE SET NULL,
  cost_code_id uuid NOT NULL REFERENCES cost_codes(id),
  UNIQUE(project_id, phase_id, cost_code_id)
);

-- ============================================================
-- FUNDING / BUDGETS
-- ============================================================

CREATE TABLE IF NOT EXISTS project_funding (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id    uuid NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  source        funding_source NOT NULL,
  amount        numeric(14,2) NOT NULL CHECK (amount >= 0),
  date_received date NOT NULL DEFAULT CURRENT_DATE,
  notes         text
);

CREATE TABLE IF NOT EXISTS project_budget_lines (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id    uuid NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  phase_id      uuid REFERENCES project_phases(id) ON DELETE SET NULL,
  cost_code_id  uuid NOT NULL REFERENCES cost_codes(id),
  budget_amount numeric(14,2) NOT NULL CHECK (budget_amount >= 0),
  baseline_date date NOT NULL DEFAULT CURRENT_DATE,
  notes         text,
  UNIQUE(project_id, phase_id, cost_code_id)
);

-- ============================================================
-- ITEMS CATALOG
-- ============================================================

CREATE TABLE IF NOT EXISTS items (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id         uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  type               item_type NOT NULL,
  name               text NOT NULL,
  unit               text NOT NULL DEFAULT 'u',
  default_unit_price numeric(14,2),
  UNIQUE(company_id, name)
);

-- ============================================================
-- DOCUMENTS ENGINE
-- ============================================================

-- Doc counters for numbering
CREATE TABLE IF NOT EXISTS document_counters (
  company_id uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  doc_type   document_type NOT NULL,
  year       int NOT NULL,
  last_no    int NOT NULL DEFAULT 0,
  PRIMARY KEY(company_id, doc_type, year)
);

CREATE TABLE IF NOT EXISTS documents (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id      uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  project_id      uuid NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  party_id        uuid REFERENCES parties(id) ON DELETE SET NULL,

  direction       document_direction NOT NULL,
  doc_type        document_type NOT NULL,

  doc_number      text,
  issue_date      date NOT NULL DEFAULT CURRENT_DATE,
  due_date        date,

  status          document_status NOT NULL DEFAULT 'DRAFT',

  total_ht        numeric(14,2) NOT NULL DEFAULT 0,
  total_tva       numeric(14,2) NOT NULL DEFAULT 0,
  total_ttc       numeric(14,2) NOT NULL DEFAULT 0,

  retention_rate  numeric(5,2),
  retention_amount numeric(14,2) NOT NULL DEFAULT 0,

  notes           text,
  created_at      timestamptz NOT NULL DEFAULT now(),

  UNIQUE(company_id, doc_type, doc_number)
);

-- Lines
CREATE TABLE IF NOT EXISTS document_lines (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  document_id   uuid NOT NULL REFERENCES documents(id) ON DELETE CASCADE,

  -- Optional explicit link to upstream line (BC/BL/Devis)
  source_line_id uuid REFERENCES document_lines(id) ON DELETE SET NULL,

  item_id       uuid REFERENCES items(id) ON DELETE SET NULL,
  description   text NOT NULL,

  quantity      numeric(14,3) NOT NULL DEFAULT 0 CHECK (quantity >= 0),
  unit          text NOT NULL DEFAULT 'u',
  unit_price    numeric(14,2) NOT NULL DEFAULT 0 CHECK (unit_price >= 0),

  -- Tax rate as percentage (e.g., 20 for 20%)
  tax_rate      numeric(5,2) NOT NULL DEFAULT 0 CHECK (tax_rate >= 0),

  phase_id      uuid REFERENCES project_phases(id) ON DELETE SET NULL,
  cost_code_id  uuid REFERENCES cost_codes(id) ON DELETE SET NULL,

  line_total_ht  numeric(14,2) NOT NULL DEFAULT 0,
  line_total_tva numeric(14,2) NOT NULL DEFAULT 0,
  line_total_ttc numeric(14,2) NOT NULL DEFAULT 0
);

-- Document links (header-level relationship)
CREATE TABLE IF NOT EXISTS document_links (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  from_document_id  uuid NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
  to_document_id    uuid NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
  link_type         text NOT NULL CHECK (link_type IN ('BASED_ON','PARTIAL','COVERS','AMENDS')),
  created_at        timestamptz NOT NULL DEFAULT now(),
  UNIQUE(from_document_id, to_document_id, link_type)
);

-- Optional explicit goods receipt table (if you need operational info)
CREATE TABLE IF NOT EXISTS goods_receipts (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  document_id     uuid NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
  received_by     uuid REFERENCES app_users(id) ON DELETE SET NULL,
  received_date   date NOT NULL DEFAULT CURRENT_DATE
);

-- ============================================================
-- TIMESHEETS / LABOR COST
-- ============================================================

CREATE TABLE IF NOT EXISTS timesheets (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id     uuid NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  employee_id    uuid NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
  work_date      date NOT NULL,
  hours          numeric(8,2),
  quantity_task  numeric(14,3),
  phase_id       uuid REFERENCES project_phases(id) ON DELETE SET NULL,
  cost_code_id   uuid REFERENCES cost_codes(id) ON DELETE SET NULL,
  notes          text,
  approval_status timesheet_status NOT NULL DEFAULT 'DRAFT',
  created_at     timestamptz NOT NULL DEFAULT now()
);

-- Optional computed/approved cost entries for labor
CREATE TABLE IF NOT EXISTS labor_cost_entries (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  timesheet_id  uuid NOT NULL REFERENCES timesheets(id) ON DELETE CASCADE,
  amount        numeric(14,2) NOT NULL CHECK (amount >= 0),
  created_at    timestamptz NOT NULL DEFAULT now()
);

-- ============================================================
-- PAYMENTS
-- ============================================================

CREATE TABLE IF NOT EXISTS payments (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id    uuid NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  project_id    uuid NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  direction     payment_direction NOT NULL,
  party_id      uuid REFERENCES parties(id) ON DELETE SET NULL,
  payment_date  date NOT NULL DEFAULT CURRENT_DATE,
  amount        numeric(14,2) NOT NULL CHECK (amount > 0),
  method        payment_method NOT NULL DEFAULT 'BANK',
  reference     text,
  notes         text,
  created_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS payment_allocations (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_id      uuid NOT NULL REFERENCES payments(id) ON DELETE CASCADE,
  document_id     uuid NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
  amount_allocated numeric(14,2) NOT NULL CHECK (amount_allocated > 0),
  UNIQUE(payment_id, document_id)
);

-- ============================================================
-- INDEXES
-- ============================================================

CREATE INDEX IF NOT EXISTS idx_parties_company_type ON parties(company_id, type);
CREATE INDEX IF NOT EXISTS idx_projects_company ON projects(company_id);
CREATE INDEX IF NOT EXISTS idx_phases_project ON project_phases(project_id);
CREATE INDEX IF NOT EXISTS idx_cost_codes_company ON cost_codes(company_id);

CREATE INDEX IF NOT EXISTS idx_documents_project ON documents(project_id);
CREATE INDEX IF NOT EXISTS idx_documents_party ON documents(party_id);
CREATE INDEX IF NOT EXISTS idx_documents_type_status ON documents(doc_type, status);

CREATE INDEX IF NOT EXISTS idx_document_lines_doc ON document_lines(document_id);
CREATE INDEX IF NOT EXISTS idx_document_lines_phase_code ON document_lines(phase_id, cost_code_id);
CREATE INDEX IF NOT EXISTS idx_document_lines_source ON document_lines(source_line_id);

CREATE INDEX IF NOT EXISTS idx_timesheets_project_date ON timesheets(project_id, work_date);
CREATE INDEX IF NOT EXISTS idx_payments_project_date ON payments(project_id, payment_date);

-- ============================================================
-- CONCEPTIONAL RULES HELPERS
-- ============================================================

-- Ensures doc_type implies correct direction (for most cases)
CREATE OR REPLACE FUNCTION cf.expected_direction(p_doc_type document_type)
RETURNS document_direction
LANGUAGE plpgsql
AS $$
BEGIN
  IF p_doc_type::text LIKE 'CLIENT_%' THEN
    RETURN 'INCOME';
  ELSIF p_doc_type::text LIKE 'SUPPLIER_%' THEN
    RETURN 'EXPENSE';
  ELSIF p_doc_type::text LIKE 'SUBCON_%' THEN
    RETURN 'EXPENSE';
  ELSE
    -- CHANGE_ORDER / CREDIT_NOTE can be flexible depending on business rules
    RETURN 'EXPENSE';
  END IF;
END $$;

CREATE OR REPLACE FUNCTION cf.check_document_direction()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  exp document_direction;
BEGIN
  exp := cf.expected_direction(NEW.doc_type);

  -- Allow generic docs to override if needed:
  IF NEW.doc_type IN ('CHANGE_ORDER','CREDIT_NOTE') THEN
    RETURN NEW;
  END IF;

  IF NEW.direction <> exp THEN
    RAISE EXCEPTION 'Invalid direction % for doc_type %. Expected %',
      NEW.direction, NEW.doc_type, exp;
  END IF;

  RETURN NEW;
END $$;

CREATE TRIGGER trg_check_doc_direction
BEFORE INSERT OR UPDATE OF doc_type, direction
ON documents
FOR EACH ROW
EXECUTE FUNCTION cf.check_document_direction();

-- ============================================================
-- DOCUMENT NUMBERING
-- Pattern: <TYPE>-<YYYY>-<00001>
-- ============================================================

CREATE OR REPLACE FUNCTION cf.generate_document_number(
  p_company_id uuid,
  p_doc_type document_type,
  p_issue_date date
) RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
  y int := EXTRACT(YEAR FROM p_issue_date);
  new_no int;
BEGIN
  INSERT INTO document_counters(company_id, doc_type, year, last_no)
  VALUES (p_company_id, p_doc_type, y, 0)
  ON CONFLICT (company_id, doc_type, year) DO NOTHING;

  UPDATE document_counters
  SET last_no = last_no + 1
  WHERE company_id = p_company_id
    AND doc_type = p_doc_type
    AND year = y
  RETURNING last_no INTO new_no;

  RETURN p_doc_type::text || '-' || y::text || '-' || lpad(new_no::text, 5, '0');
END $$;

CREATE OR REPLACE FUNCTION cf.trg_fill_document_number()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.doc_number IS NULL OR length(trim(NEW.doc_number)) = 0 THEN
    NEW.doc_number := cf.generate_document_number(NEW.company_id, NEW.doc_type, NEW.issue_date);
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER trg_fill_doc_number
BEFORE INSERT
ON documents
FOR EACH ROW
EXECUTE FUNCTION cf.trg_fill_document_number();

-- ============================================================
-- LINE TOTALS AUTO-CALC
-- ============================================================

CREATE OR REPLACE FUNCTION cf.calc_line_totals()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  ht numeric(14,2);
  tva numeric(14,2);
BEGIN
  ht := round(COALESCE(NEW.quantity,0) * COALESCE(NEW.unit_price,0), 2);
  tva := round(ht * (COALESCE(NEW.tax_rate,0) / 100.0), 2);

  NEW.line_total_ht := ht;
  NEW.line_total_tva := tva;
  NEW.line_total_ttc := ht + tva;

  RETURN NEW;
END $$;

CREATE TRIGGER trg_calc_line_totals
BEFORE INSERT OR UPDATE OF quantity, unit_price, tax_rate
ON document_lines
FOR EACH ROW
EXECUTE FUNCTION cf.calc_line_totals();

-- ============================================================
-- DOCUMENT TOTALS AUTO-RECALC
-- ============================================================

CREATE OR REPLACE FUNCTION cf.recalc_document_totals(p_document_id uuid)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  v_ht numeric(14,2);
  v_tva numeric(14,2);
  v_ttc numeric(14,2);
  v_ret_rate numeric(5,2);
BEGIN
  SELECT
    COALESCE(sum(line_total_ht),0),
    COALESCE(sum(line_total_tva),0),
    COALESCE(sum(line_total_ttc),0)
  INTO v_ht, v_tva, v_ttc
  FROM document_lines
  WHERE document_id = p_document_id;

  SELECT retention_rate
  INTO v_ret_rate
  FROM documents
  WHERE id = p_document_id;

  UPDATE documents
  SET total_ht = v_ht,
      total_tva = v_tva,
      total_ttc = v_ttc,
      retention_amount = CASE
        WHEN v_ret_rate IS NULL THEN retention_amount
        ELSE round(v_ttc * (v_ret_rate / 100.0), 2)
      END
  WHERE id = p_document_id;
END $$;

CREATE OR REPLACE FUNCTION cf.trg_recalc_document_totals()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM cf.recalc_document_totals(OLD.document_id);
    RETURN OLD;
  ELSE
    PERFORM cf.recalc_document_totals(NEW.document_id);
    RETURN NEW;
  END IF;
END $$;

CREATE TRIGGER trg_recalc_totals_ins
AFTER INSERT ON document_lines
FOR EACH ROW EXECUTE FUNCTION cf.trg_recalc_document_totals();

CREATE TRIGGER trg_recalc_totals_upd
AFTER UPDATE ON document_lines
FOR EACH ROW EXECUTE FUNCTION cf.trg_recalc_document_totals();

CREATE TRIGGER trg_recalc_totals_del
AFTER DELETE ON document_lines
FOR EACH ROW EXECUTE FUNCTION cf.trg_recalc_document_totals();

-- ============================================================
-- 3-WAY MATCHING BASICS (line-to-line enforcement)
-- Applies to:
--  - SUPPLIER_INVOICE lines must reference SUPPLIER_BC or SUPPLIER_BL line
--  - Prevent over-invoicing relative to referenced BC/BL line quantity
--  - SUBCON_INVOICE lines must reference SUBCON_BC line (if provided)
-- ============================================================

CREATE OR REPLACE FUNCTION cf.trg_validate_invoice_line_source()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_doc_type document_type;
  v_src_doc_type document_type;
  v_src_qty numeric(14,3);
  v_sum numeric(14,3);
BEGIN
  SELECT doc_type INTO v_doc_type
  FROM documents
  WHERE id = NEW.document_id;

  -- Only enforce for invoice types
  IF v_doc_type = 'SUPPLIER_INVOICE' THEN
    IF NEW.source_line_id IS NULL THEN
      RAISE EXCEPTION 'SUPPLIER_INVOICE line must reference source_line_id (BC or BL line).';
    END IF;

    SELECT d.doc_type, l.quantity
    INTO v_src_doc_type, v_src_qty
    FROM document_lines l
    JOIN documents d ON d.id = l.document_id
    WHERE l.id = NEW.source_line_id;

    IF v_src_doc_type NOT IN ('SUPPLIER_BC','SUPPLIER_BL') THEN
      RAISE EXCEPTION 'Invalid source_line_id for SUPPLIER_INVOICE. Must link to SUPPLIER_BC or SUPPLIER_BL line.';
    END IF;

    -- Over-invoicing check on the same source line
    SELECT COALESCE(sum(quantity), 0)
    INTO v_sum
    FROM document_lines il
    JOIN documents idoc ON idoc.id = il.document_id
    WHERE il.source_line_id = NEW.source_line_id
      AND idoc.doc_type = 'SUPPLIER_INVOICE'
      AND il.id <> COALESCE(NEW.id, gen_random_uuid());

    IF (v_sum + NEW.quantity) > v_src_qty THEN
      RAISE EXCEPTION 'Over-invoicing detected: invoices qty % exceeds source qty % for source_line_id %',
        (v_sum + NEW.quantity), v_src_qty, NEW.source_line_id;
    END IF;

  ELSIF v_doc_type = 'SUBCON_INVOICE' THEN
    -- Strongly recommended to link to SUBCON_BC for big packages
    IF NEW.source_line_id IS NOT NULL THEN
      SELECT d.doc_type, l.quantity
      INTO v_src_doc_type, v_src_qty
      FROM document_lines l
      JOIN documents d ON d.id = l.document_id
      WHERE l.id = NEW.source_line_id;

      IF v_src_doc_type <> 'SUBCON_BC' THEN
        RAISE EXCEPTION 'Invalid source_line_id for SUBCON_INVOICE. Must link to SUBCON_BC line.';
      END IF;

      SELECT COALESCE(sum(quantity), 0)
      INTO v_sum
      FROM document_lines il
      JOIN documents idoc ON idoc.id = il.document_id
      WHERE il.source_line_id = NEW.source_line_id
        AND idoc.doc_type = 'SUBCON_INVOICE'
        AND il.id <> COALESCE(NEW.id, gen_random_uuid());

      IF (v_sum + NEW.quantity) > v_src_qty THEN
        RAISE EXCEPTION 'Over-invoicing detected for subcontract: invoices qty % exceeds source qty %',
          (v_sum + NEW.quantity), v_src_qty;
      END IF;
    END IF;
  END IF;

  RETURN NEW;
END $$;

CREATE TRIGGER trg_validate_invoice_source
BEFORE INSERT OR UPDATE OF source_line_id, quantity
ON document_lines
FOR EACH ROW
EXECUTE FUNCTION cf.trg_validate_invoice_line_source();

-- ============================================================
-- PAYMENT ALLOCATION SAFEGUARDS
-- 1) Allocation sum must not exceed payment amount
-- 2) Allocation must not exceed invoice outstanding amount
-- ============================================================

CREATE OR REPLACE FUNCTION cf.invoice_outstanding(p_document_id uuid)
RETURNS numeric
LANGUAGE sql
AS $$
  SELECT
    GREATEST(
      d.total_ttc
      - COALESCE((
          SELECT sum(pa.amount_allocated)
          FROM payment_allocations pa
          JOIN payments p ON p.id = pa.payment_id
          WHERE pa.document_id = d.id
        ), 0),
      0
    )
  FROM documents d
  WHERE d.id = p_document_id;
$$;

CREATE OR REPLACE FUNCTION cf.trg_validate_payment_allocation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_pay_amount numeric(14,2);
  v_alloc_sum numeric(14,2);
  v_outstanding numeric(14,2);
BEGIN
  SELECT amount INTO v_pay_amount
  FROM payments
  WHERE id = NEW.payment_id;

  SELECT COALESCE(sum(amount_allocated), 0)
  INTO v_alloc_sum
  FROM payment_allocations
  WHERE payment_id = NEW.payment_id
    AND id <> COALESCE(NEW.id, gen_random_uuid());

  IF (v_alloc_sum + NEW.amount_allocated) > v_pay_amount THEN
    RAISE EXCEPTION 'Payment allocation exceeds payment amount. Allocated % + new % > payment %',
      v_alloc_sum, NEW.amount_allocated, v_pay_amount;
  END IF;

  v_outstanding := cf.invoice_outstanding(NEW.document_id);

  IF NEW.amount_allocated > v_outstanding THEN
    RAISE EXCEPTION 'Allocation % exceeds invoice outstanding % for document %',
      NEW.amount_allocated, v_outstanding, NEW.document_id;
  END IF;

  RETURN NEW;
END $$;

CREATE TRIGGER trg_validate_payment_alloc
BEFORE INSERT OR UPDATE OF amount_allocated
ON payment_allocations
FOR EACH ROW
EXECUTE FUNCTION cf.trg_validate_payment_allocation();

-- ============================================================
-- TIMESHEET -> LABOR COST ENTRY HELPER (optional automation)
-- If employee has daily_rate and timesheet is approved:
-- create/update a labor_cost_entry
-- ============================================================

CREATE OR REPLACE FUNCTION cf.trg_sync_labor_cost()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_rate numeric(14,2);
  v_amount numeric(14,2);
BEGIN
  IF NEW.approval_status <> 'APPROVED' THEN
    RETURN NEW;
  END IF;

  SELECT daily_rate INTO v_rate
  FROM employees
  WHERE id = NEW.employee_id;

  IF v_rate IS NULL THEN
    RETURN NEW;
  END IF;

  -- Simple rule: approved day = daily_rate
  v_amount := v_rate;

  INSERT INTO labor_cost_entries(timesheet_id, amount)
  VALUES (NEW.id, v_amount)
  ON CONFLICT (timesheet_id) DO UPDATE
    SET amount = EXCLUDED.amount;

  RETURN NEW;
END $$;

-- Add unique constraint for upsert target
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'uq_labor_cost_timesheet'
  ) THEN
    ALTER TABLE labor_cost_entries
      ADD CONSTRAINT uq_labor_cost_timesheet UNIQUE(timesheet_id);
  END IF;
END $$;

CREATE TRIGGER trg_sync_labor_cost
AFTER INSERT OR UPDATE OF approval_status
ON timesheets
FOR EACH ROW
EXECUTE FUNCTION cf.trg_sync_labor_cost();

-- ============================================================
-- VIEWS: Budget vs Commitments vs Actuals
-- ============================================================

-- Commitments = approved supplier BC + approved subcontract BC
-- Actuals = approved supplier invoices + approved subcontract invoices + approved labor entries
CREATE OR REPLACE VIEW v_project_cost_summary AS
WITH budget AS (
  SELECT
    pbl.project_id,
    pbl.phase_id,
    pbl.cost_code_id,
    sum(pbl.budget_amount) AS budget_amount
  FROM project_budget_lines pbl
  GROUP BY 1,2,3
),
commitments AS (
  SELECT
    d.project_id,
    dl.phase_id,
    dl.cost_code_id,
    sum(dl.line_total_ht) AS committed_amount
  FROM documents d
  JOIN document_lines dl ON dl.document_id = d.id
  WHERE d.status = 'APPROVED'
    AND d.doc_type IN ('SUPPLIER_BC','SUBCON_BC')
  GROUP BY 1,2,3
),
actual_docs AS (
  SELECT
    d.project_id,
    dl.phase_id,
    dl.cost_code_id,
    sum(dl.line_total_ht) AS actual_amount_docs
  FROM documents d
  JOIN document_lines dl ON dl.document_id = d.id
  WHERE d.status = 'APPROVED'
    AND d.doc_type IN ('SUPPLIER_INVOICE','SUBCON_INVOICE')
  GROUP BY 1,2,3
),
actual_labor AS (
  SELECT
    t.project_id,
    t.phase_id,
    t.cost_code_id,
    sum(l.amount) AS actual_amount_labor
  FROM timesheets t
  JOIN labor_cost_entries l ON l.timesheet_id = t.id
  WHERE t.approval_status = 'APPROVED'
  GROUP BY 1,2,3
),
combined_actual AS (
  SELECT
    coalesce(ad.project_id, al.project_id) AS project_id,
    coalesce(ad.phase_id, al.phase_id) AS phase_id,
    coalesce(ad.cost_code_id, al.cost_code_id) AS cost_code_id,
    coalesce(ad.actual_amount_docs,0) + coalesce(al.actual_amount_labor,0) AS actual_amount
  FROM actual_docs ad
  FULL OUTER JOIN actual_labor al
    ON ad.project_id = al.project_id
   AND ad.phase_id = al.phase_id
   AND ad.cost_code_id = al.cost_code_id
)
SELECT
  coalesce(b.project_id, c.project_id, a.project_id) AS project_id,
  coalesce(b.phase_id, c.phase_id, a.phase_id) AS phase_id,
  coalesce(b.cost_code_id, c.cost_code_id, a.cost_code_id) AS cost_code_id,

  coalesce(b.budget_amount, 0) AS budget_amount,
  coalesce(c.committed_amount, 0) AS committed_amount,
  coalesce(a.actual_amount, 0) AS actual_amount,

  coalesce(b.budget_amount, 0) - coalesce(a.actual_amount, 0) AS remaining_budget,
  coalesce(a.actual_amount, 0) - coalesce(b.budget_amount, 0) AS variance
FROM budget b
FULL OUTER JOIN commitments c
  ON b.project_id = c.project_id
 AND b.phase_id = c.phase_id
 AND b.cost_code_id = c.cost_code_id
FULL OUTER JOIN combined_actual a
  ON coalesce(b.project_id, c.project_id) = a.project_id
 AND coalesce(b.phase_id, c.phase_id) = a.phase_id
 AND coalesce(b.cost_code_id, c.cost_code_id) = a.cost_code_id;

-- ============================================================
-- OPTIONAL QUALITY-OF-LIFE VIEW: Project cashflow
-- ============================================================

CREATE OR REPLACE VIEW v_project_cashflow AS
SELECT
  p.id AS project_id,
  p.code,
  p.name,
  -- Income invoiced
  COALESCE((
    SELECT sum(d.total_ttc)
    FROM documents d
    WHERE d.project_id = p.id
      AND d.status = 'APPROVED'
      AND d.doc_type IN ('CLIENT_INVOICE','CLIENT_SITUATION')
  ),0) AS income_invoiced_ttc,

  -- Income received
  COALESCE((
    SELECT sum(pay.amount)
    FROM payments pay
    WHERE pay.project_id = p.id
      AND pay.direction = 'IN'
  ),0) AS income_received,

  -- Expense invoiced
  COALESCE((
    SELECT sum(d.total_ttc)
    FROM documents d
    WHERE d.project_id = p.id
      AND d.status = 'APPROVED'
      AND d.doc_type IN ('SUPPLIER_INVOICE','SUBCON_INVOICE')
  ),0) AS expense_invoiced_ttc,

  -- Expense paid
  COALESCE((
    SELECT sum(pay.amount)
    FROM payments pay
    WHERE pay.project_id = p.id
      AND pay.direction = 'OUT'
  ),0) AS expense_paid

FROM projects p;

-- ============================================================
-- END
-- ============================================================
