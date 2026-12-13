WITH OrderTotals AS (
    SELECT
        o.orderid,
        o.status,
        SUM(item.ArrayValue.quantity * item.ArrayValue.price) AS order_total
    FROM [orders-input] o
    CROSS APPLY GetArrayElements(o.items) AS item
    GROUP BY o.orderid, o.status, TumblingWindow(second, 30)
)
SELECT
    status,
    COUNT(*) AS order_count,
    SUM(order_total) AS total_revenue_cad
INTO [analytics-output]
FROM OrderTotals
GROUP BY status, TumblingWindow(second, 30)