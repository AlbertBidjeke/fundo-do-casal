-- Meta secreta (surpresa) e a data do casal que gerou a meta (ideias 135 e 137).
ALTER TABLE metas ADD COLUMN secreta INTEGER NOT NULL DEFAULT 0;
ALTER TABLE metas ADD COLUMN ocasiao TEXT;
