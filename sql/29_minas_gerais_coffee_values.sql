-- Official IBGE PAM state totals for the survey editions used in the backtest.
.bail on
.mode csv
.separator ","
BEGIN;
DROP TABLE IF EXISTS pam_coffee_mg_state;
CREATE TABLE pam_coffee_mg_state (
    reference_year INTEGER PRIMARY KEY,
    production_tonnes INTEGER NOT NULL CHECK (production_tonnes > 0),
    production_value_thousand_brl INTEGER NOT NULL CHECK (production_value_thousand_brl > 0)
) STRICT;
.import --skip 1 data/ibge/pam_coffee_mg_state.csv pam_coffee_mg_state
COMMIT;
