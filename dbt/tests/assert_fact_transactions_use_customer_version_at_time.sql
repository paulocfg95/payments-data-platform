-- Point-in-time check: every transaction must point to the customer version
-- that was valid at transaction_at. Returns the transactions that do not.

select
    f.transaction_id,
    f.transaction_at,
    c.valid_from,
    c.valid_to
from {{ ref('fact_transactions') }} as f
inner join {{ ref('dim_customer') }} as c
    on f.customer_sk = c.customer_sk
where
    f.transaction_at < c.valid_from
    or f.transaction_at >= c.valid_to
