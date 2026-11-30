-- SCD type 2 check on dim_customer. Returns the customers with a problem:
--   - not exactly one current version;
--   - a version that ends before it starts;
--   - a gap or an overlap: a version must end exactly when the next one starts.

with versions as (

    select
        customer_hash,
        version_number,
        valid_from,
        valid_to,
        is_current,
        lead(valid_from) over (
            partition by customer_hash
            order by version_number
        ) as next_valid_from
    from {{ ref('dim_customer') }}

),

current_counts as (

    select
        customer_hash,
        count(*) filter (where is_current) as current_versions
    from versions
    group by customer_hash

)

select
    customer_hash,
    'not exactly one current version' as problem
from current_counts
where current_versions != 1

union all

select
    customer_hash,
    'valid_to is not after valid_from' as problem
from versions
where valid_to <= valid_from

union all

select
    customer_hash,
    'gap or overlap between versions' as problem
from versions
where next_valid_from is distinct from valid_to
