-- Урок 18. Выполнить целиком в учебном проекте урока 17.
-- Только проверяет исходные данные и доступ, ничего не создаёт и не изменяет.
begin;
set transaction read only;

do $$
begin
  if current_setting('server_version_num')::integer < 150000 then
    raise exception 'Нужен PostgreSQL 15 или новее для security_invoker.';
  end if;
  if to_regclass('public.users') is null
     or to_regclass('public.chats') is null
     or to_regclass('public.chat_members') is null
     or to_regclass('public.invitations') is null then
    raise exception 'Не найдены таблицы урока 17. Проверьте проект; подготовка описана в Подготовка_Supabase.md.';
  end if;
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    raise exception 'Не найдена роль anon. Этот файл рассчитан на учебный проект Supabase.';
  end if;
  if (select count(*) from public.users) <> 4
     or (select count(*) from public.chats) <> 3
     or (select count(*) from public.chat_members) <> 4
     or (select count(*) from public.invitations) <> 4 then
    raise exception 'Ожидаются 4 пользователя, 3 чата, 4 участия, 4 приглашения. Сверьте остатки опытов урока 17; данные не изменены.';
  end if;
  if exists (
    select * from (values (1, 'Лис'), (2, 'Сова'), (3, 'Кот'), (4, 'Волк')) as e(id, nickname)
    except select id, nickname from public.users
  ) or exists (
    select * from (values (10, 'Общий'), (11, 'Игры'), (12, 'Новый чат')) as e(id, name)
    except select id, name from public.chats
  ) or exists (
    select * from (values
      (1, 1, 10, 'администратор'), (2, 2, 11, 'администратор'),
      (3, 2, 10, 'модератор'), (4, 1, 11, 'участник')
    ) as e(id, user_id, chat_id, role)
    except select id, user_id, chat_id, role from public.chat_members
  ) or exists (
    select * from (values
      (1, 1, 2, 10, 'отклонено'), (2, 1, 2, 10, 'принято'),
      (3, 2, 1, 11, 'принято'), (4, 1, 3, 10, 'ожидает')
    ) as e(id, sender_id, recipient_id, chat_id, status)
    except select id, sender_id, recipient_id, chat_id, status from public.invitations
  ) then
    raise exception 'Исходные строки отличаются от примеров урока. Сверьте данные с Подготовка_Supabase.md; автоматического сброса нет.';
  end if;
end $$;

-- Проверяем чтение с правами учебного API-клиента.
set local role anon;
do $$
begin
  if (select count(*) from public.users) <> 4
     or (select count(*) from public.chats) <> 3
     or (select count(*) from public.chat_members) <> 4
     or (select count(*) from public.invitations) <> 4 then
    raise exception 'Роль anon видит не все учебные строки. Проверьте права и политики урока 17.';
  end if;
end $$;

select 'users' as resource, count(*) as row_count from public.users
union all select 'chats', count(*) from public.chats
union all select 'chat_members', count(*) from public.chat_members
union all select 'invitations', count(*) from public.invitations;
commit;
