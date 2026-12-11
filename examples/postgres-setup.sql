-- 1. Create dedicated user and database (never use 'postgres' superuser in app .env)
CREATE USER <db_user> WITH PASSWORD '<strong_password>';
CREATE DATABASE <db_name> OWNER <db_user>;

-- 2. Grant schema privileges (PostgreSQL 15+)
\c <db_name>
GRANT ALL ON SCHEMA public TO <db_user>;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO <db_user>;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO <db_user>;