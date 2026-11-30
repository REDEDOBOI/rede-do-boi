-- ---------- Rede de Negócios: anúncios de compra e venda entre os cadastrados (atualização 4, 30/11/2026) ----------
-- Implementos, trator, carro, moto, máquinas etc. O anúncio só aparece depois que um administrador aprova.
-- O anunciante e o administrador podem retirar o anúncio a qualquer momento.
-- Pode rodar mais de uma vez sem problema.

create table if not exists public.negocios (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  tipo           text not null default 'venda' check (tipo in ('venda','compra')),  -- vendo / procuro para comprar
  categoria      text not null,                     -- Trator, Implemento, Carro...
  titulo         text not null check (length(trim(titulo)) > 2),
  descr          text not null check (length(trim(descr)) > 9),
  estado         text not null check (estado in ('novo','seminovo','usado_bom','usado_reparo','qualquer')),
  valor          numeric check (valor is null or valor >= 0),   -- vazio = a combinar
  nome           text not null check (length(trim(nome)) > 3),  -- nome completo do anunciante
  fone           text not null check (fone ~ '^55[0-9]{10,11}$'),
  endereco       text not null check (length(trim(endereco)) > 3),
  email          text,
  proprio        boolean not null default true,     -- o bem é do anunciante?
  dono           text,                              -- se for de terceiro: de quem é
  fotos          jsonb not null default '[]' check (jsonb_typeof(fotos) = 'array' and jsonb_array_length(fotos) <= 4),
  aceite_termo   timestamptz not null,              -- quando aceitou o termo de responsabilidade
  termo_versao   text not null default '1',
  status         text not null default 'pendente' check (status in ('pendente','aprovado','recusado','retirado')),
  motivo         text,                              -- motivo da recusa ou da retirada (administrador)
  retirado_por   text check (retirado_por in ('anunciante','admin')),
  aprovado_por   uuid references public.perfis(id) on delete set null,
  aprovado_em    timestamptz,
  adm_novo       boolean not null default true,     -- aviso para os administradores
  anun_novo      boolean not null default false,    -- aviso para o anunciante (aprovado, recusado, retirado)
  criado_em      timestamptz not null default now(),
  atualizado_em  timestamptz not null default now(),
  constraint neg_dono check (proprio or length(trim(coalesce(dono, ''))) > 2)
);
create index if not exists neg_status on public.negocios(status, criado_em desc);
create index if not exists neg_user on public.negocios(user_id);

-- Regras automáticas: ninguém se aprova sozinho, e quem altera o anúncio volta para a fila de aprovação
create or replace function public.neg_antes() returns trigger
language plpgsql security definer set search_path = public as $$
declare adm boolean := public.eh_admin();
begin
  if auth.uid() is null then new.atualizado_em := now(); return new; end if; -- SQL Editor / painel do Supabase
  if tg_op = 'INSERT' then
    new.user_id := auth.uid(); new.criado_em := now();
    if new.aceite_termo is null then raise exception 'É preciso aceitar o termo de responsabilidade.'; end if;
    new.aceite_termo := now();
    new.motivo := null; new.retirado_por := null; new.anun_novo := false;
    if adm then  -- anúncio do próprio administrador já entra aprovado
      new.status := 'aprovado'; new.aprovado_por := auth.uid(); new.aprovado_em := now(); new.adm_novo := false;
    else
      new.status := 'pendente'; new.aprovado_por := null; new.aprovado_em := null; new.adm_novo := true;
    end if;
    new.atualizado_em := now();
    return new;
  end if;

  new.id := old.id; new.user_id := old.user_id; new.criado_em := old.criado_em;
  if adm then
    if new.status is distinct from old.status then
      new.anun_novo := old.user_id <> auth.uid();
      new.adm_novo := false;
      if new.status = 'aprovado' then new.aprovado_por := auth.uid(); new.aprovado_em := now(); new.motivo := null; new.retirado_por := null;
      elsif new.status = 'retirado' then new.retirado_por := case when old.user_id = auth.uid() then 'anunciante' else 'admin' end;
      elsif new.status = 'pendente' then new.retirado_por := null;
      end if;
    end if;
    if old.user_id <> auth.uid() then  -- administrador não muda o conteúdo do anúncio de outra pessoa
      new.tipo := old.tipo; new.categoria := old.categoria; new.titulo := old.titulo; new.descr := old.descr; new.estado := old.estado;
      new.valor := old.valor; new.nome := old.nome; new.fone := old.fone; new.endereco := old.endereco; new.email := old.email;
      new.proprio := old.proprio; new.dono := old.dono; new.fotos := old.fotos; new.aceite_termo := old.aceite_termo; new.termo_versao := old.termo_versao;
    end if;
  elsif old.user_id = auth.uid() then
    -- anunciante: altera o anúncio, retira do ar e marca os avisos como lidos
    new.aprovado_por := old.aprovado_por; new.aprovado_em := old.aprovado_em; new.motivo := old.motivo; new.retirado_por := old.retirado_por;
    new.anun_novo := old.anun_novo and new.anun_novo;
    new.aceite_termo := case when new.aceite_termo is distinct from old.aceite_termo then now() else old.aceite_termo end;
    if old.status = 'retirado' and old.retirado_por = 'admin' then
      if new.status is distinct from old.status or (new.tipo, new.categoria, new.titulo, new.descr, new.estado, new.valor, new.nome, new.fone, new.endereco, new.email, new.proprio, new.dono, new.fotos)
         is distinct from (old.tipo, old.categoria, old.titulo, old.descr, old.estado, old.valor, old.nome, old.fone, old.endereco, old.email, old.proprio, old.dono, old.fotos) then
        raise exception 'Este anúncio foi retirado pela Rede do Boi. Faça um novo anúncio.';
      end if;
      new.status := old.status; new.adm_novo := old.adm_novo;
    elsif new.status = 'retirado' and old.status <> 'retirado' then
      new.retirado_por := 'anunciante'; new.adm_novo := old.status = 'aprovado';
    elsif (new.tipo, new.categoria, new.titulo, new.descr, new.estado, new.valor, new.nome, new.fone, new.endereco, new.email, new.proprio, new.dono, new.fotos)
          is distinct from (old.tipo, old.categoria, old.titulo, old.descr, old.estado, old.valor, old.nome, old.fone, old.endereco, old.email, old.proprio, old.dono, old.fotos)
          or (new.status = 'pendente' and old.status <> 'pendente') then
      -- mudou o anúncio (ou pediu para publicar de novo): volta para aprovação
      new.status := 'pendente'; new.adm_novo := true; new.motivo := null; new.retirado_por := null;
      new.aprovado_por := null; new.aprovado_em := null;
    else
      new.status := old.status; new.adm_novo := old.adm_novo;
    end if;
  else
    raise exception 'sem permissão';
  end if;
  new.atualizado_em := now();
  return new;
end $$;
drop trigger if exists neg_antes on public.negocios;
create trigger neg_antes before insert or update on public.negocios
  for each row execute function public.neg_antes();

alter table public.negocios enable row level security;
-- todos os cadastrados veem os anúncios aprovados; o anunciante vê os dele; administradores veem todos
drop policy if exists neg_ler on public.negocios;
create policy neg_ler on public.negocios for select to authenticated
  using (status = 'aprovado' or user_id = auth.uid() or public.eh_admin());
drop policy if exists neg_criar on public.negocios;
create policy neg_criar on public.negocios for insert to authenticated
  with check (user_id = auth.uid() and exists (select 1 from public.perfis where id = auth.uid()));
drop policy if exists neg_alterar on public.negocios;
create policy neg_alterar on public.negocios for update to authenticated
  using (user_id = auth.uid() or public.eh_admin()) with check (user_id = auth.uid() or public.eh_admin());
drop policy if exists neg_apagar on public.negocios;
create policy neg_apagar on public.negocios for delete to authenticated using (public.eh_admin());

grant select, insert, update, delete on public.negocios to authenticated;

do $$ begin
  begin alter publication supabase_realtime add table public.negocios; exception when others then null; end;
end $$;

-- Faz o servidor enxergar a tabela nova na hora
notify pgrst, 'reload schema';
