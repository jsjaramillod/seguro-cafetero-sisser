-- Original SISSER snapshot only. Null amounts stay out of the frequency denominator.
-- Preserve each positive observation, including repeated sizes, for the severity bootstrap.
SELECT year, indemnity_cents
FROM coffee_policies
WHERE state_code = 'MG' AND insurer = 'BRASILSEG COMPANHIA DE SEGUROS'
  AND year BETWEEN 2021 AND 2023 AND indemnity_cents IS NOT NULL
ORDER BY year, indemnity_cents;
