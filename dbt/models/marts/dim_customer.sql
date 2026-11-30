-- Gold: customer dimension, SCD type 2 (pseudonymized, no personal data in clear text).
-- Grain: one row per customer version. A new version starts when the city,
-- state or segment changes.
--
-- The history is rebuilt from the silver versions on every run, so it does
-- not depend on the order of the runs: backfills and full refreshes give the
-- same result.
--
-- valid_from: when the version started. The first known version starts at
--             created_at (we have no older history).
-- valid_to:   when the next version started; null for the current version.
-- customer_sk is a hash of customer_hash + updated_at: one key per version,
-- stable between runs, so old fact rows keep pointing to the right version.

with versions as (

    select
        *,
        row_number() over (
            partition by customer_hash
            order by updated_at
        ) as version_number,
        lead(updated_at) over (
            partition by customer_hash
            order by updated_at
        ) as next_updated_at
    from {{ ref('stg_customers') }}

)

select
    {{ dbt_utils.generate_surrogate_key(['customer_hash', 'updated_at']) }} as customer_sk,
    customer_hash,
    state,
    city,
    segment,
    created_at,
    case when version_number = 1 then created_at else updated_at end as valid_from,
    next_updated_at as valid_to,
    next_updated_at is null as is_current,
    version_number
from versions
