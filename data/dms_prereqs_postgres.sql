-- DMS prerequisites on PostgreSQL source
ALTER ROLE retail_user WITH REPLICATION;
CREATE EXTENSION IF NOT EXISTS pglogical;
GRANT USAGE ON SCHEMA pglogical TO retail_user;
GRANT SELECT ON ALL TABLES IN SCHEMA pglogical TO retail_user;
GRANT SELECT ON TABLE pglogical.tables TO retail_user;
GRANT SELECT ON TABLE pglogical.local_node TO retail_user;
GRANT SELECT ON TABLE pglogical.node TO retail_user;
GRANT SELECT ON TABLE pglogical.node_interface TO retail_user;

