-- One row per Brasilseg coffee policy in Minas Gerais with a recorded positive indemnity.
-- The feature table selects the PAM edition published strictly before the proposal date.
SELECT f.proposal_id, f.policy_year, f.proposal_date, p.indemnity_cents,
       f.insured_area_ha, f.sum_insured_per_ha_brl,
       f.municipal_yield_tonnes_per_ha, f.municipal_unit_value_brl_per_tonne
FROM ml_payment_features AS f
JOIN coffee_policies AS p ON p.proposal_id = f.proposal_id AND p.year = f.policy_year
WHERE p.indemnity_cents > 0 AND p.year BETWEEN 2021 AND 2024
  AND p.state_code = 'MG' AND p.insurer = 'BRASILSEG COMPANHIA DE SEGUROS'
ORDER BY f.policy_year, f.proposal_id;
