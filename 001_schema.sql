-- OURA PARFUM - schéma, RLS et fonctions serveur
-- À exécuter une fois dans Supabase > SQL Editor.

create extension if not exists pgcrypto;

-- ───────── Types ─────────
create type order_status as enum
  ('received','confirmed','preparing','out_for_delivery','delivered','cancelled');
create type staff_role as enum ('admin','employee');
create type review_status as enum ('pending','approved','rejected');

-- ───────── Tables ─────────
create table categories (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null check (slug in ('homme','femme')),
  name_ar text not null,
  name_fr text not null,
  sort_order int not null default 0
);
insert into categories (slug,name_ar,name_fr,sort_order) values
  ('homme','عطور رجالية','Parfums Homme',1),
  ('femme','عطور نسائية','Parfums Femme',2);

create table products (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references categories(id),
  name text not null,
  image_url text,
  is_visible boolean not null default true,
  is_bestseller boolean not null default false,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

-- Coût séparé : jamais visible du public ni des employés
create table product_costs (
  product_id uuid primary key references products(id) on delete cascade,
  unit_cost numeric(10,2) not null default 0 check (unit_cost >= 0)
);

create table inventory (
  product_id uuid primary key references products(id) on delete cascade,
  quantity int not null default 0 check (quantity >= 0),
  low_stock_threshold int not null default 5
);

create table customers (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  phone text unique not null,
  city text not null,
  address text not null,
  created_at timestamptz not null default now()
);

create sequence order_seq;

create table orders (
  id uuid primary key default gen_random_uuid(),
  order_number text unique not null,
  tracking_token text unique not null,
  customer_id uuid references customers(id),
  full_name text not null,
  phone text not null,
  city text not null,
  address text not null,
  items_count int not null check (items_count > 0),
  subtotal numeric(10,2) not null,
  delivery_fee numeric(10,2) not null default 0,
  total numeric(10,2) not null,
  status order_status not null default 'received',
  idempotency_key text unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index on orders (phone);
create index on orders (status, created_at desc);

create table order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references orders(id) on delete cascade,
  product_id uuid references products(id) on delete set null,
  product_name text not null
);

create table order_costs (
  order_id uuid primary key references orders(id) on delete cascade,
  perfumes_cost numeric(10,2) not null default 0,
  packaging_cost numeric(10,2) not null default 0,
  delivery_cost numeric(10,2) not null default 0
);

create table order_status_history (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references orders(id) on delete cascade,
  status order_status not null,
  changed_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table reviews (
  id uuid primary key default gen_random_uuid(),
  customer_name text not null,
  rating int not null check (rating between 1 and 5),
  comment text not null,
  status review_status not null default 'pending',
  created_at timestamptz not null default now()
);

create table expenses (
  id uuid primary key default gen_random_uuid(),
  label text not null,
  kind text not null default 'other',
  amount numeric(10,2) not null check (amount >= 0),
  expense_date date not null default current_date,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table website_settings (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);
insert into website_settings (key,value) values
  ('pricing','{"baseCount":4,"basePrice":199,"extraPrice":50,"deliveryFee":0}'),
  ('contact','{"phone":"0674273999","whatsapp":"0674273999","instagram":"oura.parfum"}'),
  ('packaging_cost_per_order','0'),
  ('delivery_cost_per_order','0');

create table admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role staff_role not null default 'employee',
  full_name text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table employee_permissions (
  user_id uuid primary key references admin_users(user_id) on delete cascade,
  can_view_orders boolean not null default true,
  can_confirm_orders boolean not null default true,
  can_update_status boolean not null default true,
  can_contact_customers boolean not null default true
);

create table notifications (
  id uuid primary key default gen_random_uuid(),
  type text not null,
  title text not null,
  body text,
  order_id uuid references orders(id) on delete cascade,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create table backup_logs (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references auth.users(id),
  file_path text not null,
  status text not null default 'done',
  created_at timestamptz not null default now()
);

-- ───────── Helpers de rôle ─────────
create function is_admin() returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from admin_users where user_id = auth.uid() and role = 'admin' and is_active);
$$;
create function is_staff() returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from admin_users where user_id = auth.uid() and is_active);
$$;

-- ───────── RLS ─────────
alter table categories enable row level security;
alter table products enable row level security;
alter table product_costs enable row level security;
alter table inventory enable row level security;
alter table customers enable row level security;
alter table orders enable row level security;
alter table order_items enable row level security;
alter table order_costs enable row level security;
alter table order_status_history enable row level security;
alter table reviews enable row level security;
alter table expenses enable row level security;
alter table website_settings enable row level security;
alter table admin_users enable row level security;
alter table employee_permissions enable row level security;
alter table notifications enable row level security;
alter table backup_logs enable row level security;

-- Public : catalogue, avis approuvés, réglages du site
create policy cat_read on categories for select using (true);
create policy cat_admin on categories for all using (is_admin()) with check (is_admin());
create policy prod_read on products for select using (is_visible or is_staff());
create policy prod_admin on products for all using (is_admin()) with check (is_admin());
create policy inv_read on inventory for select using (true);   -- sert à afficher « non disponible »
create policy inv_admin on inventory for all using (is_admin()) with check (is_admin());
create policy rev_public on reviews for select using (status = 'approved' or is_staff());
create policy rev_admin on reviews for update using (is_admin()) with check (is_admin());
create policy rev_admin_del on reviews for delete using (is_admin());
create policy set_read on website_settings for select using (true);
create policy set_admin on website_settings for all using (is_admin()) with check (is_admin());

-- Staff : commandes et clients (les employés peuvent lire et changer le statut, rien d'autre)
create policy ord_staff_read on orders for select using (is_staff());
create policy ord_staff_upd on orders for update using (is_staff()) with check (is_staff());
create policy ord_admin_del on orders for delete using (is_admin());
create policy oi_staff on order_items for select using (is_staff());
create policy osh_staff on order_status_history for select using (is_staff());
create policy cust_staff on customers for select using (is_staff());
create policy cust_admin on customers for all using (is_admin()) with check (is_admin());
create policy notif_staff on notifications for select using (is_staff());
create policy notif_staff_upd on notifications for update using (is_staff()) with check (is_staff());

-- Admin uniquement : finances, équipe, sauvegardes
create policy cost_admin on product_costs for all using (is_admin()) with check (is_admin());
create policy ocost_admin on order_costs for all using (is_admin()) with check (is_admin());
create policy exp_admin on expenses for all using (is_admin()) with check (is_admin());
create policy au_self on admin_users for select using (user_id = auth.uid() or is_admin());
create policy au_admin on admin_users for all using (is_admin()) with check (is_admin());
create policy ep_self on employee_permissions for select using (user_id = auth.uid() or is_admin());
create policy ep_admin on employee_permissions for all using (is_admin()) with check (is_admin());
create policy bk_admin on backup_logs for all using (is_admin()) with check (is_admin());
-- Pas de policy INSERT publique : les commandes et avis passent par le serveur (clé service_role).

-- ───────── Création de commande (atomique, côté serveur) ─────────
create function create_order(
  p_name text, p_phone text, p_city text, p_address text,
  p_product_ids uuid[], p_idempotency_key text
) returns table (order_number text, tracking_token text, total numeric, items_count int)
language plpgsql security definer set search_path = public as $$
declare
  s jsonb; v_base int; v_base_price numeric; v_extra numeric; v_delivery numeric;
  v_ids uuid[]; v_n int; v_subtotal numeric; v_total numeric;
  v_cust uuid; v_order uuid; v_num text; v_token text;
  v_pack numeric; v_deliv_cost numeric; v_cost numeric;
  r record;
begin
  -- Idempotence : même clé = même commande, aucun double décompte
  if p_idempotency_key is not null then
    select o.id into v_order from orders o where o.idempotency_key = p_idempotency_key;
    if found then
      return query select o.order_number, o.tracking_token, o.total, o.items_count
                   from orders o where o.id = v_order;
      return;
    end if;
  end if;

  if coalesce(trim(p_name),'') = '' or coalesce(trim(p_phone),'') = ''
     or coalesce(trim(p_city),'') = '' or coalesce(trim(p_address),'') = '' then
    raise exception 'MISSING_FIELDS';
  end if;

  select value into s from website_settings where key = 'pricing';
  v_base := (s->>'baseCount')::int; v_base_price := (s->>'basePrice')::numeric;
  v_extra := (s->>'extraPrice')::numeric; v_delivery := (s->>'deliveryFee')::numeric;

  select array_agg(distinct x order by x) into v_ids from unnest(p_product_ids) x;
  v_n := coalesce(array_length(v_ids,1),0);
  if v_n < v_base then raise exception 'MIN_COUNT_%', v_base; end if;

  -- Verrou des lignes de stock (ordre fixe = pas de deadlock) : pas de survente en concurrence
  for r in
    select i.product_id, i.quantity, p.name, p.is_visible
    from inventory i join products p on p.id = i.product_id
    where i.product_id = any(v_ids)
    order by i.product_id for update of i
  loop
    if not r.is_visible or r.quantity < 1 then raise exception 'OUT_OF_STOCK:%', r.name; end if;
  end loop;
  if (select count(*) from inventory where product_id = any(v_ids)) <> v_n then
    raise exception 'UNKNOWN_PRODUCT';
  end if;

  update inventory set quantity = quantity - 1 where product_id = any(v_ids);

  v_subtotal := v_base_price + (v_n - v_base) * v_extra;
  v_total := v_subtotal + v_delivery;

  insert into customers (full_name, phone, city, address)
  values (trim(p_name), trim(p_phone), trim(p_city), trim(p_address))
  on conflict (phone) do update set full_name = excluded.full_name,
    city = excluded.city, address = excluded.address
  returning id into v_cust;

  v_num := 'OP-' || to_char(now(),'YYMMDD') || '-' || lpad(nextval('order_seq')::text, 4, '0');
  v_token := replace(gen_random_uuid()::text,'-','');

  insert into orders (order_number, tracking_token, customer_id, full_name, phone, city, address,
                      items_count, subtotal, delivery_fee, total, idempotency_key)
  values (v_num, v_token, v_cust, trim(p_name), trim(p_phone), trim(p_city), trim(p_address),
          v_n, v_subtotal, v_delivery, v_total, p_idempotency_key)
  returning id into v_order;

  insert into order_items (order_id, product_id, product_name)
  select v_order, p.id, p.name from products p where p.id = any(v_ids);

  select coalesce(sum(c.unit_cost),0) into v_cost from product_costs c where c.product_id = any(v_ids);
  select coalesce((value #>> '{}')::numeric,0) into v_pack from website_settings where key='packaging_cost_per_order';
  select coalesce((value #>> '{}')::numeric,0) into v_deliv_cost from website_settings where key='delivery_cost_per_order';
  insert into order_costs (order_id, perfumes_cost, packaging_cost, delivery_cost)
  values (v_order, v_cost, v_pack, v_deliv_cost);

  insert into order_status_history (order_id, status) values (v_order, 'received');
  insert into notifications (type, title, body, order_id)
  values ('new_order', 'Nouvelle commande ' || v_num, trim(p_name) || ' - ' || v_n || ' parfums - ' || v_total || ' DH', v_order);

  -- Alertes de stock
  insert into notifications (type, title, body)
  select case when i.quantity = 0 then 'out_of_stock' else 'low_stock' end,
         case when i.quantity = 0 then 'Produit épuisé' else 'Stock bas' end,
         p.name || ' : ' || i.quantity || ' restant(s)'
  from inventory i join products p on p.id = i.product_id
  where i.product_id = any(v_ids) and i.quantity <= i.low_stock_threshold;

  return query select v_num, v_token, v_total, v_n;
end $$;

-- ───────── Suivi public (numéro + téléphone) ─────────
create function track_order(p_order_number text, p_phone text)
returns table (order_number text, status order_status, created_at timestamptz,
               history jsonb)
language sql security definer set search_path = public as $$
  select o.order_number, o.status, o.created_at,
         (select coalesce(jsonb_agg(jsonb_build_object('status', h.status, 'at', h.created_at) order by h.created_at), '[]'::jsonb)
          from order_status_history h where h.order_id = o.id)
  from orders o
  where o.order_number = p_order_number and o.phone = trim(p_phone);
$$;

create function track_order_by_token(p_token text)
returns table (order_number text, status order_status, created_at timestamptz,
               history jsonb)
language sql security definer set search_path = public as $$
  select o.order_number, o.status, o.created_at,
         (select coalesce(jsonb_agg(jsonb_build_object('status', h.status, 'at', h.created_at) order by h.created_at), '[]'::jsonb)
          from order_status_history h where h.order_id = o.id)
  from orders o where o.tracking_token = p_token;
$$;

-- ───────── Changement de statut : historique, notifications, remise en stock ─────────
create function on_order_status_change() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status then
    new.updated_at := now();
    insert into order_status_history (order_id, status, changed_by) values (new.id, new.status, auth.uid());
    if new.status = 'cancelled' then
      update inventory set quantity = quantity + 1
      where product_id in (select product_id from order_items where order_id = new.id and product_id is not null);
      insert into notifications (type,title,order_id) values ('order_cancelled','Commande annulée ' || new.order_number, new.id);
    elsif new.status = 'delivered' then
      insert into notifications (type,title,order_id) values ('order_delivered','Commande livrée ' || new.order_number, new.id);
    end if;
  end if;
  return new;
end $$;
create trigger trg_order_status before update on orders
for each row execute function on_order_status_change();

-- Les employés ne peuvent modifier QUE le statut d'une commande
create function restrict_employee_order_update() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not is_admin() then
    if (new.total, new.subtotal, new.items_count, new.full_name, new.phone, new.city, new.address, new.order_number)
       is distinct from
       (old.total, old.subtotal, old.items_count, old.full_name, old.phone, old.city, old.address, old.order_number) then
      raise exception 'FORBIDDEN';
    end if;
  end if;
  return new;
end $$;
create trigger trg_order_employee before update on orders
for each row execute function restrict_employee_order_update();

-- Fonctions réservées au serveur (clé service_role)
revoke execute on function create_order(text,text,text,text,uuid[],text) from public, anon, authenticated;
revoke execute on function track_order(text,text) from public, anon, authenticated;
revoke execute on function track_order_by_token(text) from public, anon, authenticated;
grant execute on function create_order(text,text,text,text,uuid[],text) to service_role;
grant execute on function track_order(text,text) to service_role;
grant execute on function track_order_by_token(text) to service_role;

-- ───────── Stockage des images (bucket public en lecture) ─────────
insert into storage.buckets (id, name, public) values ('site-images','site-images', true)
on conflict (id) do nothing;
create policy img_read on storage.objects for select using (bucket_id = 'site-images');
create policy img_admin on storage.objects for all
  using (bucket_id = 'site-images' and is_admin()) with check (bucket_id = 'site-images' and is_admin());
