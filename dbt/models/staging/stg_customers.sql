-- Silver: every version of each customer, pseudonymized (LGPD).
-- Grain: one row per customer and updated_at (one row per version).
--
-- Raw has a full snapshot of the registry for every day. Most days repeat
-- the same versions, so we keep one row per (customer, updated_at): the one
-- from the latest load. This history feeds the SCD type 2 dim_customer.
--
-- CPF and email become salted hashes. The name is not selected on purpose
-- (data minimization): it does not move past the raw layer.

with customer_rows as (

    select
        {{ pseudonymize("regexp_replace(cpf, '[^0-9]', '', 'g')") }} as customer_hash,
        {{ pseudonymize("lower(trim(email))") }} as email_hash,
        upper(trim(state)) as state,
        trim(city) as city,
        created_at::timestamp as created_at,
        segment,
        -- Rows loaded before v1.1 have no updated_at: the customer had not changed yet.
        coalesce(updated_at, created_at)::timestamp as updated_at,
        dt,
        loaded_at
    from {{ source('raw', 'customers') }}
    where cpf is not null

),

ranked as (

    select
        *,
        row_number() over (
            partition by customer_hash, updated_at
            order by dt desc, loaded_at desc
        ) as row_rank
    from customer_rows

)

select
    customer_hash,
    email_hash,
    state,
    city,
    created_at,
    segment,
    updated_at,
    dt as snapshot_date,
    loaded_at
from ranked
where row_rank = 1
