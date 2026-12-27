# Billing Reconciliation & Variance Analysis Dashboard

A Power BI dashboard that reconciles invoices against payments and shows the collections team where the money is stuck and who to call first.

**Tools:** Power BI (DAX, data modelling) · SQL (MySQL) · Excel

**Data:** Simulated invoices and payments (amounts in INR), built for portfolio purposes.

![Dashboard](dashboard.png)

## Business problem

Finance teams issue invoices and receive payments separately. Payments arrive late, partially, or in excess, so it is hard to answer:

* How much of what we invoiced have we actually collected?
* How much is still outstanding, and how old is it?
* Which customers should the collections team call first?
* Does the whole picture tally back to the invoiced total?

## Data

Synthetic (simulated) dataset built for this project, since real billing data is confidential.

|Table|Description|
|-|-|
|`invoices`|One row per invoice: invoice\_id, customer\_name, invoice\_date, invoice amount|
|`payments`|Simulated payments (payments.csv) with payment\_date and amount paid|
|`Reconciliation`|Invoice-level view: invoiced, collected, outstanding, excess paid, payment status|
|`Date`|Date table, related to `Reconciliation[invoice_date]`|

632 invoices in total. Each invoice is classified as **Matched**, **Unpaid**, **Short Paid** or **Excess Paid**.

## Dashboard contents

|Visual|Purpose|
|-|-|
|KPI cards|Total Invoiced, Total Collected, Excess Paid, Outstanding Amount, Collection Rate (excl. excess)|
|Invoice Details table|Invoice-level status, sorted by outstanding, with a total row|
|Invoices by Payment Status|Count of Matched / Unpaid / Short Paid / Excess Paid|
|Outstanding by Ageing Bucket|Current, 1-30, 31-60, 61-90, 90+ days (driven by the As Of Date slicer)|
|Invoiced vs Collected by Month|Monthly trend; collections are attributed by payment date|
|Top 10 Customers by Outstanding|Collections priority list, with concentration (Top 10 Share) in the title|
|Short Paid Amount, Matched %|Quality of payments|
|Control Check|Recon Status shows **Reconciled ✓** when the numbers tally|

## Key numbers

|Metric|Value|
|-|-|
|Total Invoiced|₹56,020,697|
|Total Collected|₹41,993,646|
|Outstanding|₹14,905,661|
|Excess Paid|₹878,610|
|Collection Rate (excl. excess)|73.39%|
|Matched invoices|375 of 632 (59.34%)|
|Unpaid / Short Paid / Excess Paid|158 / 62 / 37 invoices|

**Reconciliation check:** Collected + Outstanding − Excess Paid = Invoiced
(41,993,646 + 14,905,661 − 878,610 = 56,020,697)

## Insights

1. **Ageing risk:** about 32% of outstanding sits in the 90+ days bucket (4.84M), the largest single bucket.
2. **Concentration:** the Top 10 customers account for **57.9%** of outstanding. The top three are Cedar Compliance Group (1.02M), Peak Arbitration Centre (0.96M) and Zenith Claims Management (0.95M).
3. **Payment quality:** only 59.34% of invoices are fully matched; 62 are short paid and 37 are overpaid and need refund or adjustment review.
4. **Recommendation:** start collections with the Top 10 list, prioritising those with 90+ day balances.
5. **Possible duplicates:** 12 invoices (₹951,670) match another invoice on customer, category, date and amount. They are included in the totals and should be verified before follow-up.

## Selected DAX

Concentration measure used in the Top 10 chart title:

```DAX
Top 10 Share =
VAR Top10 =
    TOPN ( 10, ALL ( Reconciliation[customer_name] ), [Outstanding Amount] )
VAR Top10Total =
    SUMX ( Top10, [Outstanding Amount] )
VAR GrandTotal =
    CALCULATE ( [Outstanding Amount], ALL ( Reconciliation[customer_name] ) )
RETURN
    DIVIDE ( Top10Total, GrandTotal )
```

```DAX
Top 10 Title =
"Top 10 Customers by Outstanding | Top 10 Share: "
    & FORMAT ( [Top 10 Share], "0.0%" )
```

Other measures in the model: Outstanding Amount, Collection Rate (excl. excess), Short Paid Amount, Matched %, ageing bucket logic driven by the As Of Date, Collected by Month (uses `TREATAS` on payment date), and Recon Status.

## SQL build (MySQL 8+)

[`reconciliation.sql`](reconciliation.sql) rebuilds the reconciliation in MySQL from the raw invoice and payment tables.

|Step|What it does|SQL used|
|-|-|-|
|Cleaning views|Convert text columns to dates and decimals|`CAST`, `STR_TO_DATE`|
|`reconciliation` view|One row per invoice with collected, outstanding, excess and status|`LEFT JOIN`, `GROUP BY`, `CASE`|
|Control check|Collected + Outstanding − Excess Paid = Invoiced|Aggregates|
|Status, collection rate, ageing|Status counts, collection rate, outstanding by days past due (as of 30 Sep 2026)|`DATEDIFF`, window share of total|
|Top 10 customers|Ranked by outstanding, with cumulative share|CTEs, `RANK`, `SUM() OVER`|
|Monthly trends|Running total of collections by payment month; month-on-month change in invoicing|`SUM() OVER`, `LAG`|

**To run it:** create a database named `billing_recon`, import `invoices.csv` and `payments.csv` as tables `invoices` and `payments` with all columns as text, then run the script.

## Design notes

* Every visual and the invoice table total tie back to the same 56,020,697 invoiced figure.
* Collected by Month uses payment date, so the monthly trend shows when cash actually arrived, not when the invoice was raised.
* The Top 10 chart uses a Top N visual filter on `customer_name` by Outstanding Amount.

## Roadmap

* \[ ] Payment Status slicer
* \[ ] Page 2: Variance Analysis
* \[ ] Python (pandas) version of the reconciliation in `reconciliation.ipynb`

## Files

```
├── Billing Reconciliation.pbix   Power BI dashboard
├── Billing Reconciliation.xlsx   Reconciliation workbook (invoice-level)
├── invoices.csv                  Simulated invoices (input for SQL)
├── payments.csv                  Simulated payments
├── reconciliation.sql            MySQL build
├── dashboard.png                 Dashboard screenshot
└── README.md
```

## Author

**Sam Dhanraj Denny** · Aspiring Data Analyst · SQL · Power BI · Excel · GitHub: [SamDenny1004](https://github.com/SamDenny1004)

