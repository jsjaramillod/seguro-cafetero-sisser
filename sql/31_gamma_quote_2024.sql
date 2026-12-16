-- Read the full prior and pricing cohorts before selecting training payments and literal dashes.
SELECT p.proposal_id, p.year AS policy_year, p.proposal_date, p.original_indemnity,
       p.indemnity_cents, p.sum_insured_cents, f.proposal_id AS feature_key,
       f.insured_area_ha, f.sum_insured_per_ha_brl
FROM coffee_policies AS p
LEFT JOIN ml_payment_features AS f
       ON f.proposal_id = p.proposal_id AND f.policy_year = p.year
WHERE p.state_code = 'MG' AND p.insurer = 'BRASILSEG COMPANHIA DE SEGUROS'
  AND p.year IN (2023, 2024)
ORDER BY p.year, p.proposal_id;
