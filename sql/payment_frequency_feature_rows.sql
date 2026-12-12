-- Shared underwriting features, labels and strict publication-date join for training and validation.
CREATE TEMP VIEW ml_feature_rows AS
SELECT p.proposal_id, p.year AS policy_year, p.proposal_date, p.indemnity_cents > 0 AS paid,
       p.insured_area_ha,
       CASE WHEN p.insured_area_ha > 0 THEN (p.sum_insured_cents / 100.0) / p.insured_area_ha END AS sum_insured_per_ha_brl,
       c.reference_year AS pam_reference_year, c.published_on AS pam_published_on,
       CASE WHEN m.production_tonnes > 0 AND m.harvested_area_ha > 0
            THEN 1.0 * m.production_tonnes / m.harvested_area_ha END AS municipal_yield_tonnes_per_ha,
       CASE WHEN m.production_value_thousand_brl > 0 AND m.production_tonnes > 0
            THEN 1000.0 * m.production_value_thousand_brl / m.production_tonnes END AS municipal_unit_value_brl_per_tonne
FROM ml_policies AS p
LEFT JOIN ml_calendar AS c ON c.published_on = (
    SELECT max(release.published_on) FROM ml_calendar AS release
    WHERE release.published_on < p.proposal_date
)
LEFT JOIN ml_pam AS m ON m.reference_year = c.reference_year AND m.municipality_code = p.municipality_code;
