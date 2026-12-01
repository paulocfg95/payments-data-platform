-- Approved amount per day next to the Selic rate of the same day.
-- The BCB value comes as text in bronze, so it is cast here.
with approved as (
    select
        dt,
        round(sum(amount), 2) as approved_amount
    from transactions
    where
        dt between '2026-11-25' and '2026-11-27'
        and status = 'approved'
    group by dt
),

selic as (
    select
        dt,
        cast(valor as double) as selic_rate
    from bcb_sgs
    where
        dt between '2026-11-25' and '2026-11-27'
        and series_name = 'selic'
)

select
    a.dt,
    a.approved_amount,
    s.selic_rate
from approved as a
left join selic as s
    on a.dt = s.dt
order by a.dt;
