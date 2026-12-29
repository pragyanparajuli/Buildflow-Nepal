-- BuildFlow Nepal core ERP schema. Initial foundation, not final production RLS.
create extension if not exists pgcrypto;
create type public.app_role as enum ('owner','admin','project_manager','engineer','accountant','storekeeper','procurement','hr','viewer');
create type public.project_status as enum ('planning','active','on_hold','completed','archived');
create type public.document_status as enum ('draft','submitted','approved','rejected','paid','cancelled');
create type public.journal_status as enum ('draft','posted','void');
create type public.stock_movement_type as enum ('receipt','issue','transfer_in','transfer_out','adjustment','return');

create table public.companies (
 id uuid primary key default gen_random_uuid(), name text not null, legal_name text, pan_vat_no text,
 registration_no text, address text, district text not null default 'Kathmandu', province text not null default 'Bagmati',
 country text not null default 'Nepal', base_currency char(3) not null default 'NPR',
 fiscal_year_start_month int not null default 7 check(fiscal_year_start_month between 1 and 12), created_at timestamptz not null default now()
);
create table public.profiles (
 user_id uuid primary key references auth.users(id) on delete cascade, full_name text not null default '', phone text,
 active boolean not null default true, created_at timestamptz not null default now()
);
create table public.company_members (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade, role public.app_role not null default 'viewer',
 active boolean not null default true, unique(company_id,user_id)
);
create index company_members_user_idx on public.company_members(user_id);
create function public.is_company_member(cid uuid) returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from company_members m where m.company_id=cid and m.user_id=auth.uid() and m.active); $$;
create function public.has_company_role(cid uuid, roles public.app_role[]) returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from company_members m where m.company_id=cid and m.user_id=auth.uid() and m.active and m.role=any(roles)); $$;

create table public.fiscal_years(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 name text not null, start_date date not null, end_date date not null, is_current boolean not null default false,
 check(end_date>=start_date), unique(company_id,name));
create table public.projects(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 code text not null, name text not null, client_name text, client_contact text, site_address text, district text not null default 'Kathmandu',
 contract_value numeric(18,2) not null default 0, start_date date, planned_end_date date, actual_end_date date,
 status public.project_status not null default 'planning', project_manager uuid references profiles(user_id), notes text,
 created_at timestamptz not null default now(), unique(company_id,code));
create table public.project_members(project_id uuid not null references projects(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade, project_role text not null default 'member', primary key(project_id,user_id));

create table public.rate_sources(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 title text not null, issuing_authority text, district text not null, fiscal_year text not null, published_date date,
 source_url text, attachment_path text, verified boolean not null default false, created_at timestamptz not null default now());
create table public.rate_items(id uuid primary key default gen_random_uuid(), source_id uuid not null references rate_sources(id) on delete cascade,
 item_code text, description text not null, unit text not null, rate numeric(18,4) not null check(rate>=0), category text);
create table public.estimates(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 project_id uuid references projects(id) on delete set null, estimate_no text not null, title text not null, district text not null default 'Kathmandu',
 fiscal_year text, revision int not null default 1, status public.document_status not null default 'draft',
 subtotal numeric(18,2) not null default 0, tax_total numeric(18,2) not null default 0, grand_total numeric(18,2) not null default 0,
 created_by uuid references auth.users(id), created_at timestamptz not null default now(), unique(company_id,estimate_no,revision));
create table public.boq_items(id uuid primary key default gen_random_uuid(), estimate_id uuid not null references estimates(id) on delete cascade,
 parent_id uuid references boq_items(id) on delete cascade, item_no text, description text not null, unit text not null,
 quantity numeric(18,4) not null default 0, rate numeric(18,4) not null default 0,
 amount numeric(18,2) generated always as(round(quantity*rate,2)) stored, rate_item_id uuid references rate_items(id),
 measurement_note text, sort_order int not null default 0);
create table public.drawings(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 project_id uuid references projects(id) on delete cascade, estimate_id uuid references estimates(id) on delete set null,
 filename text not null, storage_path text not null, format text not null check(format in ('DWG','PDF','DXF')),
 revision text, page_count int, status text not null default 'uploaded', uploaded_by uuid references auth.users(id), uploaded_at timestamptz not null default now());
create table public.takeoff_items(id uuid primary key default gen_random_uuid(), drawing_id uuid not null references drawings(id) on delete cascade,
 boq_item_id uuid references boq_items(id) on delete set null, page_no int, layer_name text, entity_handle text, element_type text,
 raw_value numeric(20,6), calibrated_value numeric(20,6), unit text, formula text, confidence numeric(5,2),
 review_status text not null default 'needs_review', reviewed_by uuid references auth.users(id), reviewed_at timestamptz, source_geometry jsonb);
create table public.bbs_items(id uuid primary key default gen_random_uuid(), estimate_id uuid not null references estimates(id) on delete cascade,
 boq_item_id uuid references boq_items(id) on delete set null, bar_mark text not null, member text, diameter_mm numeric(8,2) not null,
 shape_code text, quantity int not null default 1, dimensions_mm jsonb not null default '{}', cutting_length_mm numeric(12,2),
 total_length_m numeric(14,3), unit_weight_kg_m numeric(10,5), total_weight_kg numeric(14,3), assumptions text, checked_by uuid references auth.users(id));

create table public.project_tasks(id uuid primary key default gen_random_uuid(), project_id uuid not null references projects(id) on delete cascade,
 parent_id uuid references project_tasks(id) on delete cascade, title text not null, description text, planned_start date, planned_finish date,
 actual_start date, actual_finish date, progress numeric(5,2) not null default 0 check(progress between 0 and 100),
 status text not null default 'not_started', assigned_to uuid references profiles(user_id), predecessor_ids uuid[] not null default '{}', sort_order int not null default 0);
create table public.site_diaries(id uuid primary key default gen_random_uuid(), project_id uuid not null references projects(id) on delete cascade,
 report_date date not null, weather text, workforce_count int, work_completed text, delays text, safety_notes text,
 materials_used jsonb not null default '[]', photos text[] not null default '{}', submitted_by uuid references auth.users(id), created_at timestamptz not null default now());
create table public.clients(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 name text not null, contact_person text, phone text, email text, address text, pan_vat_no text);
create table public.invoices(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 project_id uuid references projects(id) on delete set null, client_id uuid references clients(id) on delete set null,
 invoice_no text not null, invoice_date date not null default current_date, due_date date, status public.document_status not null default 'draft',
 subtotal numeric(18,2) not null default 0, tax_total numeric(18,2) not null default 0, retention numeric(18,2) not null default 0,
 total numeric(18,2) not null default 0, notes text, unique(company_id,invoice_no));
create table public.invoice_items(id uuid primary key default gen_random_uuid(), invoice_id uuid not null references invoices(id) on delete cascade,
 boq_item_id uuid references boq_items(id) on delete set null, description text not null, unit text not null, quantity numeric(18,4) not null,
 rate numeric(18,4) not null, amount numeric(18,2) generated always as(round(quantity*rate,2)) stored);

create table public.accounts(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 code text not null, name text not null, account_type text not null check(account_type in ('asset','liability','equity','income','expense')),
 parent_id uuid references accounts(id), active boolean not null default true, unique(company_id,code));
create table public.journals(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 journal_no text not null, journal_date date not null default current_date, narration text, status public.journal_status not null default 'draft',
 source_type text, source_id uuid, posted_by uuid references auth.users(id), posted_at timestamptz, unique(company_id,journal_no));
create table public.journal_lines(id uuid primary key default gen_random_uuid(), journal_id uuid not null references journals(id) on delete cascade,
 account_id uuid not null references accounts(id), description text, debit numeric(18,2) not null default 0, credit numeric(18,2) not null default 0,
 project_id uuid references projects(id), check(debit>=0 and credit>=0 and not(debit>0 and credit>0)));

create table public.suppliers(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 name text not null, contact_person text, phone text, email text, address text, pan_vat_no text);
create table public.materials(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 sku text, name text not null, category text, unit text not null, reorder_level numeric(18,3) not null default 0, unique(company_id,sku));
create table public.stores(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 project_id uuid references projects(id) on delete cascade, name text not null, location text);
create table public.stock_movements(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 store_id uuid not null references stores(id), material_id uuid not null references materials(id), movement_type public.stock_movement_type not null,
 quantity numeric(18,3) not null check(quantity>0), unit_cost numeric(18,4) not null default 0, movement_date date not null default current_date,
 reference text, notes text, created_by uuid references auth.users(id), transfer_group uuid);
create table public.purchase_requests(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 project_id uuid references projects(id) on delete set null, request_no text not null, status public.document_status not null default 'draft',
 requested_by uuid references auth.users(id), required_date date, notes text, unique(company_id,request_no));
create table public.purchase_orders(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 supplier_id uuid references suppliers(id), project_id uuid references projects(id), po_no text not null, order_date date not null default current_date,
 expected_date date, status public.document_status not null default 'draft', total numeric(18,2) not null default 0, unique(company_id,po_no));
create table public.purchase_order_items(id uuid primary key default gen_random_uuid(), purchase_order_id uuid not null references purchase_orders(id) on delete cascade,
 material_id uuid references materials(id), description text not null, unit text not null, quantity numeric(18,3) not null,
 rate numeric(18,4) not null, amount numeric(18,2) generated always as(round(quantity*rate,2)) stored);

create table public.employees(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 employee_no text not null, full_name text not null, phone text, job_title text, employment_type text, join_date date,
 base_salary numeric(18,2) not null default 0, active boolean not null default true, unique(company_id,employee_no));
create table public.attendance(id uuid primary key default gen_random_uuid(), employee_id uuid not null references employees(id) on delete cascade,
 work_date date not null, status text not null check(status in ('present','absent','leave','holiday','half_day')), hours numeric(5,2),
 project_id uuid references projects(id), notes text, unique(employee_id,work_date));
create table public.payroll_runs(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies(id) on delete cascade,
 period_start date not null, period_end date not null, status public.document_status not null default 'draft', created_at timestamptz not null default now(),
 check(period_end>=period_start));
create table public.payroll_items(id uuid primary key default gen_random_uuid(), payroll_run_id uuid not null references payroll_runs(id) on delete cascade,
 employee_id uuid not null references employees(id), gross_pay numeric(18,2) not null default 0, deductions numeric(18,2) not null default 0,
 net_pay numeric(18,2) not null default 0);
create table public.audit_log(id bigint generated always as identity primary key, company_id uuid not null references companies(id) on delete cascade,
 actor_id uuid references auth.users(id), action text not null, table_name text not null, record_id text, old_data jsonb, new_data jsonb,
 created_at timestamptz not null default now());

-- Initial RLS: company-scoped SELECT and conservative admin writes on company-owned parent tables.
-- Replace/extend with per-role policies and project membership rules before production.
do $$ declare t text; begin
 foreach t in array array['fiscal_years','projects','rate_sources','estimates','drawings','clients','invoices','accounts','journals','suppliers','materials','stores','stock_movements','purchase_requests','purchase_orders','employees','payroll_runs','audit_log'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('create policy %I on public.%I for select using (public.is_company_member(company_id))',t||'_member_select',t);
  execute format('create policy %I on public.%I for insert with check (public.has_company_role(company_id,array[''owner'',''admin'']::public.app_role[]))',t||'_admin_insert',t);
  execute format('create policy %I on public.%I for update using (public.has_company_role(company_id,array[''owner'',''admin'']::public.app_role[])) with check (public.has_company_role(company_id,array[''owner'',''admin'']::public.app_role[]))',t||'_admin_update',t);
 end loop;
end $$;
alter table public.profiles enable row level security;
create policy profiles_self on public.profiles for all using(user_id=auth.uid()) with check(user_id=auth.uid());
alter table public.company_members enable row level security;
create policy members_select on public.company_members for select using(public.is_company_member(company_id));
create policy members_admin on public.company_members for all using(public.has_company_role(company_id,array['owner','admin']::public.app_role[])) with check(public.has_company_role(company_id,array['owner','admin']::public.app_role[]));

-- Child tables require parent-join policies; module-specific INSERT/UPDATE/DELETE policies remain to be added.
do $$ declare x record; begin
 for x in select * from (values ('project_members','project_id','projects'),('boq_items','estimate_id','estimates'),
 ('takeoff_items','drawing_id','drawings'),('bbs_items','estimate_id','estimates'),('project_tasks','project_id','projects'),
 ('site_diaries','project_id','projects'),('invoice_items','invoice_id','invoices'),('journal_lines','journal_id','journals'),
 ('purchase_order_items','purchase_order_id','purchase_orders'),('attendance','employee_id','employees'),('payroll_items','payroll_run_id','payroll_runs'),
 ('rate_items','source_id','rate_sources')) as v(child,fk,parent) loop
  execute format('alter table public.%I enable row level security',x.child);
  execute format('create policy %I on public.%I for select using (exists(select 1 from public.%I p where p.id=%I and public.is_company_member(p.company_id)))',x.child||'_member_select',x.child,x.parent,x.fk);
 end loop;
end $$;

-- Create a private Supabase Storage bucket named `drawings` separately and add storage.objects policies.
