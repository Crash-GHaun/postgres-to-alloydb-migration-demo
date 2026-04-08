## Data and SQL Guide

This folder contains schema, data generation, and DMS prerequisite SQL scripts.

### Files
- `schema.sql`: core retail tables (`products`, `inventory`, `inventory_movements`)
- `generate_inventory.go`: produces large mock CSV datasets
- `dms_prereqs_postgres.sql`: source DB-level DMS requirements in `postgres`
- `dms_prereqs_retail.sql`: app DB-level DMS requirements in `retail`
- `out/`: generated CSV artifacts (ignored in git)

### Why these steps are needed
- **Schema first (`make seed-sql`)**:
  - ensures tables/indexes exist before bulk loading
- **Bulk CSV import (`make import-csv`)**:
  - creates ~1M row baseline quickly for migration size/throughput realism
- **DMS prerequisites (`make dms-prereqs`)**:
  - grants replication role to migration user
  - enables `pglogical` extension
  - applies required grants on `pglogical` schema/tables

### Typical sequence
1. `make generate-data`
2. `make upload-seed`
3. `make seed-sql`
4. `make import-csv`
5. `make dms-prereqs`

### Regeneration notes
- Regenerating data overwrites output files in `data/out/`.
- If re-importing into a partially loaded DB, clean tables first or recreate the instance to avoid PK conflicts.

