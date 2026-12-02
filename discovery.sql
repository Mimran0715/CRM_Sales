-- SELECT * FROM pipeline_enriched LIMIT 10;

--SELECT sales_agent, manager,
--       COUNT(win_flag)                  AS closed_deals,
--       SUM(win_flag)                    AS wins,
--       ROUND(AVG(win_flag) * 100, 1)    AS win_rate_pct
--FROM pipeline_enriched
--GROUP BY sales_agent, manager
--ORDER BY win_rate_pct;

--SELECT manager,
--       COUNT(*) FILTER (WHERE deal_stage = 'Won')   AS wins,
--       SUM(close_value)                             AS closed_revenue,
--       ROUND(AVG(win_flag) * 100, 1)                AS win_rate_pct
--FROM pipeline_enriched
--GROUP BY manager
--ORDER BY closed_revenue DESC;

--SELECT product,
--       COUNT(win_flag)                AS closed_deals,
--       ROUND(AVG(win_flag) * 100, 1)  AS win_rate_pct,
--       SUM(close_value)               AS closed_revenue
--FROM pipeline_enriched
--GROUP BY product
--ORDER BY closed_revenue DESC;

--SELECT close_quarter, COUNT(*) AS closed_deals, SUM(close_value) AS revenue
--FROM pipeline_enriched
--WHERE close_quarter IS NOT NULL
--GROUP BY close_quarter
--ORDER BY close_quarter;

SELECT sector, COUNT(*) AS wins, SUM(close_value) AS closed_revenue
FROM pipeline_enriched
WHERE deal_stage = 'Won' AND sector IS NOT NULL
GROUP BY sector
ORDER BY closed_revenue DESC;