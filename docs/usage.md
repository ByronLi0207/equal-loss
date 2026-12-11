# Usage

Run the examples from the checkout root. See [Get the code](../README.md#get-the-code) for setup.

## Compare two outcome models from a CSV

The file has one row per unit with `y,a,q,m0_a,m1_a,m0_b,m1_b`. The suffixes `_a` and `_b` label the two outcome models.

The reader accepts the short names above and the long names from saved-run exports, such as `Observed outcome`, `Assignment probability` and `Model A control prediction`. For a [plain CSV with mixed headers](#write-a-weekly-report), each missing short name can fall back to its long name. In the default CSV format, complete short-name and long-name layouts keep their original precedence.

Use UTF-8 CSV with one physical line per observation. Include both treated and control observations, with complete numeric data and out-of-sample predictions from both models on the same rows. The candidates share `q`, which must be strictly between 0 and 1.

Use unique column names. Headers may contain surrounding spaces and use either case. Extra columns, blank lines, a UTF-8 BOM and CRLF are accepted. The leading row-name column from base R's `write.csv()` and unnamed trailing columns with no values are ignored.

Use a period as the decimal mark. A quoted `"1,240"` is read as 1240. To convert decimal-comma values, write `1.240` and `0.050` for `1,240` and `0,050`, or use the [decimal-comma option for plain prediction reports and scores](#read-a-decimal-comma-export).

Treatment accepts `0`/`1`, `FALSE`/`TRUE` and `fail`/`pass`. Write assignment probabilities as decimals or with an explicit percent sign, such as `40%`.

See the [job-training case](case-nsw.md#prepare-the-input) for a train/test split and the commands that build this CSV from public data. The [class-size case](case-star.md#prepare-the-input) builds the same CSV from a school experiment. The [sore throat case](case-gargle.md#prepare-the-input) builds it from a surgery trial.

## Prepare predictions from an experiment CSV

The [synthetic coupon experiment](../examples/crm-offer.csv) has 24 customers in each month. The outcome is net margin over 30 days in USD per customer. The recorded offer probabilities are 0.40 for email and 0.60 for app.

Use October to train and November to compare. Model A uses prior margin, orders and channel. Model B adds prior app sessions. The script fits each model with base R's linear regression separately for the two treatment groups.

```sh
Rscript --vanilla scripts/compare-aipw.R --prepare examples/crm-offer.csv \
  --output crm-aipw.csv --id customer_id --date campaign_month \
  --treatment offer_assigned --probability offer_probability \
  --outcome net_margin_30d_usd --train 2026-10 --holdout 2026-11 \
  --categorical assignment_channel \
  --model-a '~ prior_30d_net_margin_usd + prior_30d_orders + assignment_channel' \
  --model-b '~ prior_30d_net_margin_usd + prior_30d_orders + assignment_channel + prior_30d_app_sessions'
```

```text
Prepared predictions for 24 held-out rows using 24 training rows.
Wrote crm-aipw.csv.
```

The CSV keeps the original ID, observed outcome `y`, treatment `a`, assignment probability `q` and the four predictions. In `m0_a` and `m1_a`, `0` means control, `1` means treated and `_a` means model A. The `_b` columns are for model B. Import IDs as text to keep leading zeros.

For this plain prediction CSV, keep the preparation command and outcome unit for reference. To save them in the CSV, [save experiment settings for a monthly report](#save-experiment-settings-for-a-monthly-report).

To rerun for another pair of months, set `--train` and `--holdout` in YYYY-MM order. The date column accepts YYYY-MM, YYYY-MM-DD, YYYY/MM/DD and M/D/YYYY by default. Set `--date-order dmy` to read year-last slash dates as D/M/YYYY, even when both interpretations give valid dates.

An ISO timestamp such as `2026-11-01T00:05:00.125+02:00` uses the calendar date written in the export, so this row belongs to November. Use `YYYY-MM-DDTHH:MM:SS` with seconds from `00` through `59`, optional fractional seconds, and a `Z` or signed `HH:MM` offset.

Use the exported column names in the options and formulas. For headers with spaces, use shell quotes around the option value (such as `--id 'Customer ID'`) and backticks inside a single-quoted formula (such as `` --model-a '~ `Prior Orders`' ``). When a name has no exact match after case and space trimming, a single variant using horizontal whitespace (including tabs and non-breaking spaces), underscores or hyphens is accepted. Unused columns are ignored.

Use one row per unit across the two months, with both treatment groups in each month. If an observed outcome is pending, wait for it and re-export. Use assignment probabilities from the experiment and predictors measured before treatment. List each text predictor with its own `--categorical` option. Every held-out category must appear in both training groups for the models that use it.

For semicolon-separated experiment exports, `--input-format csv2` reads ungrouped decimal-comma numbers, including probabilities such as `37,5%`. Its output is a standard comma-separated prediction CSV with decimal points, ready for `--report`.

```sh
mkdir -p .work
Rscript --vanilla scripts/compare-aipw.R --prepare examples/meter-response.csv \
  --input-format csv2 --output .work/meter-predictions.csv --id 'Meter ID' \
  --date 'Assignment Month' --treatment 'Reminder Assigned' --probability 'Assignment Chance' \
  --outcome 'Peak kWh' --train 2026-10 --holdout 2026-11 --model-a '~ `Prior peak kWh`' \
  --model-b '~ `Prior peak kWh` + `Prior off-peak kWh`'
```

```text
Prepared predictions for 24 held-out rows using 24 training rows.
Wrote .work/meter-predictions.csv.
```

Use the `crm-aipw.csv` created above for the paired comparison.

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics crm-aipw.csv
```

```text
A minus B is -0.671576 (SE 3.39443, nominal 95% Wald interval [-7.32454, 5.98139]). The interval includes zero.
```

This [synthetic advising export](../examples/advising-cohorts.csv) records the assignment date as day/month/year. The November predictions start with enrollment ID `00017100`.

```sh
mkdir -p .work
Rscript --vanilla scripts/compare-aipw.R --prepare examples/advising-cohorts.csv \
  --output .work/advising-predictions.csv --id 'Enrollment ID' --date 'Assignment Date' \
  --date-order dmy --treatment 'Advising invite' --probability 'Assignment Chance' \
  --outcome 'Study minutes' --train 2026-10 --holdout 2026-11 \
  --model-a '~ `Baseline minutes`' --model-b '~ `Baseline minutes` + `Prior credits`'
```

```text
Prepared predictions for 24 held-out rows using 24 training rows.
Wrote .work/advising-predictions.csv.
```

In the [synthetic activation export](../examples/activation-timestamps.csv), the November holdout starts with session `00009200` and includes `00009201`, which was assigned late on the last day of the month.

```sh
mkdir -p .work
Rscript --vanilla scripts/compare-aipw.R --prepare examples/activation-timestamps.csv \
  --output .work/activation-predictions.csv --id 'Session ID' --date 'Assigned At' \
  --treatment 'Setup Guide' --probability 'Guide Chance' --outcome 'Setup Minutes' \
  --train 2026-10 --holdout 2026-11 --model-a '~ `Prior Sessions`' \
  --model-b '~ `Prior Sessions` + `Prior Help Views`'
```

```text
Prepared predictions for 24 held-out rows using 24 training rows.
Wrote .work/activation-predictions.csv.
```

To see all preparation options, run the preparation help command.

```sh
Rscript --vanilla scripts/compare-aipw.R --prepare --help
```

```text
Usage: Rscript --vanilla scripts/compare-aipw.R --prepare <experiment.csv>
       --output <path> --id <column>
       --treatment <column> --probability <column> --outcome <column>
       (--date <column> --train <YYYY-MM> --holdout <YYYY-MM> [--date-order mdy|dmy] | --folds <K>)
       --model-a '~ predictor' --model-b '~ predictor + another'
       [--categorical <column>] [--input-format csv2]
       [--campaign-id <id> --snapshot-date <YYYY-MM-DD> --unit <outcome unit>
        [--tolerance <difference>] [--run-record <settings.csv>]]

Fit each formula separately in the control and treated training rows.
Write a CSV of held-out predictions with the original IDs.
For month splits, year-last slash dates are month first unless you set --date-order dmy.
Timestamps with Z or a signed UTC offset use the calendar date written in the source.
With --folds, hold out each fold once and use all rows in the CSV.
Use the recorded assignment probabilities between 0 and 1.
Predictors are numeric unless listed with --categorical (repeat as needed).
Use --input-format csv2 for semicolon-separated experiments with decimal commas.
In month mode, set the campaign ID, snapshot date and unit together to save report settings.
Use --run-record to save settings separately and start the predictions CSV with its header.
```

### Cross-fit predictions from one export

With `--folds K`, the script reproducibly splits each treatment group into K folds, fits on the other folds and predicts each row once with both models. Use at least two folds and at most the size of the smaller treatment group. The script prints the source columns it used and writes predictions in input order.

```sh
mkdir -p .work
Rscript --vanilla scripts/compare-aipw.R --prepare examples/crm-offer.csv \
  --folds 4 --output .work/crm-offer-folds.csv --id customer_id \
  --treatment offer_assigned --probability offer_probability --outcome net_margin_30d_usd \
  --model-a '~ prior_30d_net_margin_usd' --model-b '~ 1'
```

```text
Prepared out-of-fold predictions for 48 rows using 4 folds.
Used columns: ID 'customer_id', treatment 'offer_assigned', probability 'offer_probability', outcome 'net_margin_30d_usd', predictors 'prior_30d_net_margin_usd'.
Wrote .work/crm-offer-folds.csv.
```

## Write a monthly Markdown report

Run the block below to create `crm-margin-predictions.csv` from the [synthetic retail example](../examples/crm-margin.csv) and write the report. The 72 customers are split between September and October. Offer probabilities are 0.40 for email, 0.60 for app push and 0.50 for SMS. The outcome is the 30-day net margin after coupon cost, in CAD per customer.

Set the training month, holdout month and formulas once for both commands.

```sh
train_month=2026-09
holdout_month=2026-10
model_a='~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel'
model_b="$model_a + prior_30d_app_sessions"

Rscript --vanilla scripts/compare-aipw.R --prepare examples/crm-margin.csv \
  --output crm-margin-predictions.csv --id customer_id --date assignment_date \
  --treatment offer_assigned --probability offer_probability \
  --outcome net_margin_30d_cad --categorical acquisition_channel \
  --train "$train_month" --holdout "$holdout_month" \
  --model-a "$model_a" --model-b "$model_b"

Rscript --vanilla scripts/compare-aipw.R --report crm-margin-predictions.csv \
  --output crm-margin-report.md --unit 'CAD per customer' \
  --train "$train_month" --holdout "$holdout_month" \
  --model-a "$model_a" --model-b "$model_b"
```

Set `--unit` to the unit of the observed outcome. The report gets the group counts from the prediction rows. Use the original `customer_id` in `crm-margin-predictions.csv` to look up a customer.

```text
Prepared predictions for 36 held-out rows using 36 training rows.
Wrote crm-margin-predictions.csv.
A minus B is 3.15226 (SE 2.99125, nominal 95% Wald interval [-2.71049, 9.01501]). The interval includes zero.
Wrote crm-margin-report.md.
```

The report contains the following Markdown.

```markdown
# Held-out model comparison

- Prediction file: `crm-margin-predictions.csv`
- Outcome unit: `CAD per customer`. Mean squared prediction error uses squared outcome units.
- Training month: 2026-09
- Holdout month: 2026-10
- Holdout rows: 36 (20 control, 16 treated)
- Model A formula: `~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel`
- Model B formula: `~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel + prior_30d_app_sessions`

| Model | Estimated effect | Nominal 95% Wald interval | Mean squared prediction error |
| --- | ---: | ---: | ---: |
| A | 11.3294 | [-0.853665, 23.5126] | 136.979 |
| B | 8.17718 | [0.295829, 16.0585] | 107.372 |
| A minus B | 3.15226 | [-2.71049, 9.01501] | N/A |
```

If weights are concentrated, the terminal prints `Warning: concentrated weights. See the report for details.` The note below the table gives each flagged group's weight effective sample size, row count and largest weight share.

To see all report options, run the report help command.

```sh
Rscript --vanilla scripts/compare-aipw.R --report --help
```

```text
Usage: Rscript --vanilla scripts/compare-aipw.R --report <predictions.csv>
       --output <report.md> [--run-record <settings.csv>] [--tolerance <difference>]

Write one Markdown table for model A, model B and their paired difference.
Use --run-record for the settings saved in a separate file during --prepare.
If the prediction CSV contains settings, the report uses them directly.
Use --input-format csv2 for plain semicolon-separated predictions with decimal commas.
Without saved settings, supply --unit, --train, --holdout, --model-a and --model-b.
For external predictions, supply --unit, --holdout, --holdout-method, --model-a-version and --model-b-version. Optionally set --train.
Use YYYY-MM or YYYY-Www for the external holdout. Optional training must use the same format.
Set --tolerance in outcome units to judge the paired interval against a symmetric range.
The report lists any groups with concentrated weights below the table.
```

## Save experiment settings for a monthly report

The [synthetic retention experiment](../examples/retention.csv) has 96 members. September is for training and October is held out. The offer probabilities are 0.25 for email, 0.50 for SMS and 0.75 for app push. The 30-day net margin already subtracts the coupon cost. Model B adds app sessions measured before assignment.

Set the campaign ID, export snapshot date and outcome unit during preparation. Use a tolerance agreed before reviewing the results. Here the team wants to keep changes within 0.50 CAD per customer. The report reads the saved settings directly from the prediction CSV.

```sh
mkdir -p .work
train_month=2026-09
holdout_month=2026-10
model_a='~ prior_margin_30d_cad + prior_orders_30d + crm_channel'
model_b="$model_a + app_sessions_30d"

Rscript --vanilla scripts/compare-aipw.R --prepare examples/retention.csv \
  --output .work/retention-predictions.csv --id loyalty_id --date assignment_date \
  --treatment offer_assigned --probability offer_probability --outcome margin_30d_cad \
  --categorical crm_channel --train "$train_month" --holdout "$holdout_month" \
  --model-a "$model_a" --model-b "$model_b" \
  --campaign-id RETENTION-OCT-26 --snapshot-date 2026-12-02 \
  --unit 'CAD per customer' --tolerance 0.50

Rscript --vanilla scripts/compare-aipw.R --report .work/retention-predictions.csv \
  --output .work/retention-report.md
```

```text
Prepared predictions for 48 held-out rows using 48 training rows.
Wrote .work/retention-predictions.csv.
A minus B is -0.248165 (SE 0.31759, nominal 95% Wald interval [-0.870631, 0.3743]). The paired interval crosses a tolerance boundary.
Wrote .work/retention-report.md.
```

The report contains the following Markdown.

```markdown
# Held-out model comparison

- Prediction file: `retention-predictions.csv`
- Source CSV: `examples/retention.csv`
- Campaign ID: `RETENTION-OCT-26`
- Snapshot date: 2026-12-02
- Column mapping: ID `loyalty_id`, date `assignment_date`, treatment `offer_assigned`, probability `offer_probability`, outcome `margin_30d_cad`
- Categorical predictors: `crm_channel`
- Run record version: 1
- Outcome unit: `CAD per customer`. Mean squared prediction error uses squared outcome units.
- Training month: 2026-09
- Holdout month: 2026-10
- Holdout rows: 48 (20 control, 28 treated)
- Model A formula: `~ prior_margin_30d_cad + prior_orders_30d + crm_channel`
- Model B formula: `~ prior_margin_30d_cad + prior_orders_30d + crm_channel + app_sessions_30d`
- Tolerance range: [-0.50, 0.50]

| Model | Estimated effect | Nominal 95% Wald interval | Mean squared prediction error |
| --- | ---: | ---: | ---: |
| A | 0.729484 | [-1.68168, 3.14065] | 17.4723 |
| B | 0.977649 | [-1.26637, 3.22167] | 13.088 |
| A minus B | -0.248165 | [-0.870631, 0.3743] | N/A |

The paired interval crosses a tolerance boundary.
```

The decision uses the unrounded paired interval. Within tolerance means both endpoints lie inside or on the limits. Entirely outside means the interval shares no values with the tolerance range. Otherwise it crosses a boundary. Here the lower endpoint is below -0.50, so the interval does not establish that the change is small enough.

Archive the original export with the prediction CSV and report. The report records the source path as passed to `--prepare`. To use another month pair from the same export, change the two month variables and rerun both commands. For a new export, update its path, campaign ID and snapshot date as needed.

The prediction CSV starts with the saved settings, a blank line and then the header and data. Treatment assigned is 1 for an offer and 0 for control. In Excel, import the ID column as text to keep leading zeros such as `00000049`. For analysis in R, skip the settings and start at the prediction header. The comparison and diagnostics commands detect the header automatically.

`--tolerance` is optional and takes a nonnegative number. If the prediction CSV has no saved tolerance, `--report` can take one. For manual reporting from a plain CSV, supply the unit, months and formulas on the report command.

## Share prediction rows and a run record

The [synthetic winback experiment](../examples/crm-winback.csv) has 36 members in August for training and 36 in October for the comparison. The outcome is 30-day net margin after coupon cost, in CAD per customer. The offer probabilities are 0.40 for email, 0.50 for SMS and 0.60 for app push. Model B adds app sessions from before assignment.

Use `--run-record` to save the experiment settings in a separate CSV. The prediction file then starts with the header. Set `--campaign-id`, `--snapshot-date` and `--unit` for the run record. The tolerance is optional. The record also keeps the source, column mapping, training and holdout months, and formulas.

```sh
mkdir -p .work
model_a='~ prior_margin_30d_cad + prior_orders_30d + crm_channel'
model_b="$model_a + app_sessions_30d"

Rscript --vanilla scripts/compare-aipw.R --prepare examples/crm-winback.csv \
  --output .work/winback-predictions.csv --run-record .work/winback-run.csv \
  --id loyalty_id --date assignment_date --treatment offer_assigned \
  --probability p_offer --outcome margin_30d_cad --categorical crm_channel \
  --train 2026-08 --holdout 2026-10 --model-a "$model_a" --model-b "$model_b" \
  --campaign-id WINBACK-OCT --snapshot-date 2026-12-02 \
  --unit 'CAD per customer' --tolerance 0.50

Rscript --vanilla scripts/compare-aipw.R --report .work/winback-predictions.csv \
  --run-record .work/winback-run.csv --output .work/winback-report.md

Rscript --vanilla scripts/compare-aipw.R --scores .work/winback-predictions.csv \
  --run-record .work/winback-run.csv --output .work/winback-scores.csv
```

```text
Prepared predictions for 36 held-out rows using 36 training rows.
Wrote .work/winback-predictions.csv.
Wrote .work/winback-run.csv.
A minus B is 2.18359 (SE 2.35837, nominal 95% Wald interval [-2.43874, 6.80592]). The paired interval crosses a tolerance boundary.
Wrote .work/winback-report.md.
Exported AIPW scores for 36 rows.
Wrote .work/winback-scores.csv.
```

The Markdown report gives the tolerance decision and then the three-row comparison.

```markdown
| Model | Estimated effect | Nominal 95% Wald interval | Mean squared prediction error |
| --- | ---: | ---: | ---: |
| A | 1.97458 | [-5.6061, 9.55526] | 86.0961 |
| B | -0.209011 | [-5.59686, 5.17884] | 92.5339 |
| A minus B | 2.18359 | [-2.43874, 6.80592] | N/A |
```

Archive the source export, prediction CSV and run record together. Rerun the report command with the archived pair to recreate the Markdown. The report checks the exact prediction file against the checksum in the record. Use a copy for sorting or edits.

Read the prediction and score CSVs from the first row. In Excel, use Text/CSV import and keep `loyalty_id` as text to preserve leading zeros. In base R, read the UTF-8 lines first and remove the byte order mark from the header.

```r
rows <- readLines(".work/winback-predictions.csv", encoding = "UTF-8")
rows[1] <- sub("^\ufeff", "", rows[1])
predictions <- read.csv(text = rows, encoding = "UTF-8", check.names = FALSE,
                        colClasses = c(loyalty_id = "character"), na.strings = NULL)
```

The score CSV has the original ID, `score_a`, `score_b` and `score_a_minus_b`. All three scores use the outcome unit. Join by `loyalty_id` to look up a member. Sort by the absolute value of `score_a_minus_b` to find the largest row differences. The paired estimate is the average of that column.

`--scores` uses the only named column outside the prediction fields as the ID. It can also read the ID name from settings saved inside the CSV. If your file has several extra columns, use `--id loyalty_id` with your ID column name.

For a lot-level audit, `--scores --run-record` checks the prediction file against the record and uses the saved ID column. Keep the checked score export with the report generated from the same pair.

```sh
mkdir -p .work
Rscript --vanilla scripts/compare-aipw.R --prepare examples/line-inspection.csv \
  --output .work/inspection-predictions.csv --run-record .work/inspection-run.csv \
  --id 'Lot ID' --date Month --treatment 'Second Review' --probability 'Review Probability' \
  --outcome 'Review Minutes' --train 2026-10 --holdout 2026-11 --model-a '~ `Prior Lot Size`' \
  --model-b '~ `Prior Lot Size` + `Prior Rejects`' --campaign-id PACK-LINE-REVIEW \
  --snapshot-date 2026-12-07 --unit 'minutes per lot' --tolerance 1
Rscript --vanilla scripts/compare-aipw.R --scores .work/inspection-predictions.csv \
  --run-record .work/inspection-run.csv --output .work/inspection-scores.csv
```

```text
Exported AIPW scores for 24 rows.
Wrote .work/inspection-scores.csv.
```

## Summarize several campaigns

The BC, AB and ON winback exports are synthetic CRM data. Each has 48 October training rows and 48 November holdout rows. The outcome is 30-day net margin after coupon cost, in CAD per member. Model B adds app sessions from before assignment.

Prepare the campaign files once. The [campaign list](../examples/winback-batch.csv) has the columns `prediction_csv` and `run_record`. Relative paths start in the folder that holds the list. Keep each prediction file with its original run record so the checksum can verify the pair.

```sh
mkdir -p .work
model_a='~ prior_margin_30d_cad + prior_orders_30d + crm_channel'
model_b="$model_a + app_sessions_30d"
for region in bc ab on; do
  campaign=$(printf '%s' "$region" | tr '[:lower:]' '[:upper:]')
  Rscript --vanilla scripts/compare-aipw.R --prepare "examples/winback-$region.csv" \
    --output ".work/$region-pred.csv" --run-record ".work/$region-run.csv" \
    --id member_id --date assignment_date --treatment winback_assigned \
    --probability assignment_probability --outcome margin_30d_cad --categorical crm_channel \
    --train 2026-10 --holdout 2026-11 --model-a "$model_a" --model-b "$model_b" \
    --campaign-id "WINBACK-$campaign-NOV" --snapshot-date 2026-12-31 \
    --unit 'CAD per member' --tolerance 0.50 || break
done
```

Run the summary using the saved pairs.

```sh
Rscript --vanilla scripts/compare-aipw.R --batch examples/winback-batch.csv \
  --output .work/management-summary.csv
```

```text
Compared 3 campaigns (1 within tolerance, 1 outside tolerance, 1 crossing a tolerance boundary).
Wrote .work/management-summary.csv.
```

The UTF-8 CSV starts with these lines.

```csv
"Campaign ID","Holdout month","Outcome unit","Holdout rows","Model A effect","Model B effect","A minus B","95% interval lower","95% interval upper","Tolerance","Tolerance decision"
"WINBACK-BC-NOV","2026-11","CAD per member",48,5.5905586135869516,5.6810396945862411,-0.0904810809992886,-0.19959519473648851,0.018633032737911309,"0.50","Within tolerance"
```

The CSV keeps list order and has one row per campaign and holdout month. The interval is the paired nominal 95% Wald interval. A tolerance of 0.50 gives a range of −0.50 to 0.50 in the outcome unit. A run record without a tolerance gets `No tolerance set`. In Excel, import `Campaign ID` as text to preserve leading zeros.

For a Markdown handoff, use `--format markdown` and a `.md` output path in the same command. Settings shared by all rows appear above the table. A footer identifies campaign runs with concentrated weights and gives the affected group's maximum weight share and weight effective sample size.

This [synthetic transit alert experiment](../examples/harbour-alerts.csv) compares platform wait times with and without an early alert. One treated journey was assigned with a probability of 1%.

```sh
mkdir -p .work
Rscript --vanilla scripts/compare-aipw.R --prepare examples/harbour-alerts.csv \
  --output .work/harbour-predictions.csv --run-record .work/harbour-run.csv \
  --id 'Journey ID' --date 'Assigned date' --treatment 'Early alert' \
  --probability 'Assignment probability' --outcome 'Platform wait minutes' \
  --train 2026-10 --holdout 2026-11 --model-a '~ `Prior wait minutes`' \
  --model-b '~ `Prior wait minutes` + `Prior connections`' \
  --campaign-id HARBOUR-ALERT --snapshot-date 2026-12-07 \
  --unit 'minutes per journey' --tolerance 1
printf '%s\n' 'prediction_csv,run_record' 'harbour-predictions.csv,harbour-run.csv' > .work/harbour-list.csv
Rscript --vanilla scripts/compare-aipw.R --batch .work/harbour-list.csv \
  --output .work/harbour-handoff.md --format markdown
```

```markdown
## Concentrated weights

- HARBOUR-ALERT (2026-11): treated (max share 68.4932%, weight ESS 2.11217 of 24).

Check treatment overlap for these campaign runs.
```

## Report predictions made outside equal-loss

The [synthetic ON fold predictions](../examples/winback-on-folds.csv) use the same 48 November members from the batch example. Within each treatment arm, rows alternate between two folds. Each member's predictions come from models trained on the other fold. The CSV retains `member_id` and the [required prediction columns](#compare-two-outcome-models-from-a-csv).

Supply the holdout month and method, both model versions and the outcome unit. When supplied, the training month can match the holdout month for external predictions.

```sh
mkdir -p .work
Rscript --vanilla scripts/compare-aipw.R --report examples/winback-on-folds.csv \
  --output .work/on-two-fold-report.md --unit 'CAD per member' \
  --train 2026-11 --holdout 2026-11 --holdout-method 'Two folds within November, split by treatment arm' \
  --model-a-version baseline-v1 --model-b-version sessions-v2 --tolerance 0.50
```

```text
A minus B is 3.07634 (SE 1.73321, nominal 95% Wald interval [-0.320685, 6.47336]). The paired interval crosses a tolerance boundary.
Wrote .work/on-two-fold-report.md.
```

The three-row report records the prediction filename, unit, holdout method and model versions above the estimates. See the [conditions for interpreting the interval](#interpret-the-intervals).

### Write a weekly report

For external predictions, use an ISO week such as `2026-W49` to label the holdout. If you supply `--train`, use a week in the same format at or before the holdout.

The [synthetic permit export](../examples/permit-review-week.csv) mixes short and long headers. It compares first-review handling time for permits randomly assigned a pre-review checklist with permits handled as usual.

```sh
mkdir -p .work
Rscript --vanilla scripts/compare-aipw.R --report examples/permit-review-week.csv \
  --output .work/permit-review-report.md --unit 'minutes per permit' \
  --holdout 2026-W49 --holdout-method 'Frozen models on a separate permit intake cohort' \
  --model-a-version intake-v3 --model-b-version intake-metadata-v4 --tolerance 2
Rscript --vanilla scripts/compare-aipw.R --scores examples/permit-review-week.csv \
  --id 'Permit ID' --output .work/permit-review-scores.csv
```

```text
A minus B is 0.618056 (SE 1.35083, nominal 95% Wald interval [-2.02952, 3.26563]). The paired interval crosses a tolerance boundary.
Wrote .work/permit-review-report.md.
Exported AIPW scores for 48 rows.
Wrote .work/permit-review-scores.csv.
```

The report records `Holdout week: 2026-W49`. The score CSV keeps each permit ID, including leading zeros.

### Read a decimal-comma export

For plain external predictions exported with semicolons and decimal commas, use `--input-format csv2` with `--report` or `--scores`. Use ungrouped numbers such as `1234,5` and quote text containing a semicolon, as in this [parcel packing export](../examples/packing-scan-week.csv). Each long header is used only when its short header is absent.

```sh
mkdir -p .work
Rscript --vanilla scripts/compare-aipw.R --report examples/packing-scan-week.csv \
  --input-format csv2 --output .work/packing-scan-report.md --unit 'minutes per parcel' \
  --holdout 2026-W49 --holdout-method 'Frozen models on a separate parcel cohort' \
  --model-a-version packing-base-v2 --model-b-version packing-route-v3 --tolerance 0.5
Rscript --vanilla scripts/compare-aipw.R --scores examples/packing-scan-week.csv \
  --input-format csv2 --id 'Parcel ID' --output .work/packing-scan-scores.csv
```

```text
A minus B is 0.0108507 (SE 0.136276, nominal 95% Wald interval [-0.256246, 0.277947]). The paired interval is within the tolerance.
Wrote .work/packing-scan-report.md.
Exported AIPW scores for 48 rows.
Wrote .work/packing-scan-scores.csv.
```

## Export the comparison as CSV

The terminal summary gives the width ratio B/A and recommends the narrower interval for precision when the paired 95% interval contains zero. If the interval excludes zero, it calls for reviewing the difference between estimates.

Use `--details` for CSV with more digits, score-based standard errors, the fitted probability range and `interval_width_ratio_to_a`. A is the reference at 1, and the ratio is undefined if A has zero width.

```sh
Rscript --vanilla scripts/compare-aipw.R --details examples/campaign-spend.csv
```

```csv
candidate,n,mse,ate,se,ci_lower,ci_upper,q_min,q_max,interval_width_ratio_to_a
a,8,2087.5,158.272569444444,44.08813929216,71.8614042864257,244.683734602463,0.2,0.8,1
b,8,2087.5,52.4913194444444,27.0436994972009,-0.513357578793183,105.495996467682,0.2,0.8,0.613400790584281
```

## Estimate the difference between the models

Use the same synthetic customer spend example as in the README.

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics examples/campaign-spend.csv
```

```text
A minus B is 105.781 (SE 55.2283, nominal 95% Wald interval [-2.46421, 214.027]). The interval includes zero.
```

Use `--diagnostics` to see how much the effect estimate changes when you switch from model B to model A on the same rows. Augmented inverse probability weighting (AIPW) combines predicted outcomes with the probabilities of receiving treatment. The paired estimate averages the two models' score differences across rows. The standard error is the sample standard deviation of those differences divided by the square root of the sample size. The interval describes uncertainty in the average score difference. See the [conditions for the interval](#interpret-the-intervals).

When `q` is the true treatment assignment probability, both estimates are unbiased for the same average treatment effect under the causal assumptions and with outcome models trained without the rows they predict. The population A minus B difference is zero. A nonzero estimate reflects sampling variation, and an interval that excludes zero is a false positive.

Compare held-out mean squared prediction error to judge outcome prediction accuracy. With known assignment probabilities, compare the individual effect standard errors or interval widths to judge precision. If the supplied probabilities are wrong, the paired difference can reflect unequal bias. Ranking the estimates by bias requires evidence beyond the paired comparison.

## Export the paired difference and weights

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics --details examples/campaign-spend.csv
```

```csv
n,delta_ate,delta_se,delta_ci_lower,delta_ci_upper,control_n,control_q_min,control_q_max,control_weight_min,control_weight_max,control_max_weight_share,treated_n,treated_q_min,treated_q_max,treated_weight_min,treated_weight_max,treated_max_weight_share,control_weight_ess,treated_weight_ess
8,105.78125,55.2282891550252,-2.46420767161335,214.026707671613,4,0.2,0.75,1.25,4,0.442736356648732,4,0.25,0.8,1.25,4,0.429530201342282,3.27261741566625,3.30322868620741
```

Each group reports its count, the range of `q`, the range of observed weights (`1/(1-q)` for controls and `1/q` for treated units), and the fraction of total group weight carried by its largest weight.
The CSV also reports weight effective sample size (ESS) for each group. It is the squared sum of the weights divided by the sum of their squares.
Every comparison writes a warning to the standard error stream (`stderr`) if one row carries more than 50% of its group's weight or if weight ESS falls below 60% of the group's row count.
These cutoffs flag concentrated weights. Check the fitted treatment probabilities before interpreting the intervals.

## See command options

```sh
Rscript --vanilla scripts/compare-aipw.R --help
```

```text
Usage: Rscript --vanilla scripts/compare-aipw.R [--details] <predictions.csv>
       Rscript --vanilla scripts/compare-aipw.R --diagnostics [--details] <predictions.csv>
       Rscript --vanilla scripts/compare-aipw.R --report <predictions.csv> [options]
       Rscript --vanilla scripts/compare-aipw.R --scores <predictions.csv> --output <scores.csv> [--id <column>] [--run-record <settings.csv> | --input-format csv2]
       Rscript --vanilla scripts/compare-aipw.R --batch <list.csv> --output <file> [--format csv|markdown]

Compare two outcome models using predictions on the same held-out observations.
The CSV needs y,a,q,m0_a,m1_a,m0_b,m1_b and rows from both treatment groups.
Use a period as the decimal mark. A quoted "1,240" is read as 1240.
If a comma is the decimal mark in your source, export 1.240 instead of "1,240".
Use --details for CSV output with standard errors and the fitted probability range.
Use --diagnostics for the paired A minus B estimate and nominal 95% Wald interval.
Add --details for one CSV row with the paired result and both groups' weight diagnostics.
Use --report --help for a three-row Markdown report with the experiment settings.
Use --batch --help to summarize a list of predictions and run records.
Comparisons warn on stderr if one row carries more than 50% of its group's weight
or if a group's weight effective sample size is below 60% of its row count.
```

The help command exits with status 0. An input with only one treatment group exits with status 1.

## Interpret the intervals

The nominal 95% Wald intervals rely on independent observations and a reasonable normal approximation. A causal interpretation requires no unmeasured confounding and overlap between the treatment groups.

The eight-row README example illustrates the output. With samples this small, Wald intervals can cover the true effect less often than the nominal 95%, even when the treatment assignment probabilities are correct.

Out-of-sample fitting can still leave model bias and reduce coverage. See the [refitting results](../paper/method.md#sensitivity-to-the-near-tie-rule).

The study simulates treatments and outcomes in simple designs with known effects, including the design with public regional covariates. Effect sizes in real data depend on the models and the data.

## See how equal prediction error changes coverage

Two models can have the same prediction error and still differ in coverage, the rate at which their confidence intervals capture the true treatment effect. In the reinforcing pattern, errors in predicted outcomes and treatment probabilities combine to push the estimate in the same direction across groups. In the cancelling pattern, those pushes offset each other across groups.

Run the reinforcing example from the shell.

```sh
Rscript --vanilla -e 'source("R/fixed.R"); m <- fixed_moments(fixed_design(n=4000L, overlap="good", rate="fixed", alignment="reinforcing")); print(round(c(bias=m$bias,expected_mse=m$mse),4))'
```

Compare both patterns in R. The `#>` comments show the console output.

```r
source("R/fixed.R")

reinforcing <- fixed_moments(fixed_design(n = 4000L, overlap = "good", rate = "fixed", alignment = "reinforcing"))
cancelling  <- fixed_moments(fixed_design(n = 4000L, overlap = "good", rate = "fixed", alignment = "cancelling"))

round(c(bias = reinforcing$bias, expected_mse = reinforcing$mse), 4)
#>         bias expected_mse
#>       0.1469       1.1225
round(c(bias = cancelling$bias, expected_mse = cancelling$mse), 4)
#>         bias expected_mse
#>       0.0000       1.1225
```

Both models have the same prediction loss. One has a bias of about 0.15 against a true effect of 1. At 4,000 observations that bias pushes coverage of a nominal 95% interval far below 95%.

![Coverage of nominal 95% AIPW intervals by sample size and error pattern.](../validation/equal-loss.png)

When two candidates are nearly tied on validation loss, compare their effect estimates and intervals.

## Compute scores in R

`R/fixed.R` computes AIPW scores using treatment probabilities and predicted outcomes under treatment and control.

```sh
Rscript --vanilla -e 'source("R/fixed.R"); scores <- aipw_score(y=c(0,2), a=c(0,1), q=c(0.5,0.5), m0=c(0,0), m1=c(1,1)); print(scores); print(mean(scores)); print(sd(scores)/sqrt(length(scores)))'
```

The output gives the scores, their mean and the standard error.

```text
[1] 1 3
[1] 2
[1] 1
```

`y` is the outcome, `a` the 0/1 treatment, `q` the fitted treatment probability, and `m0`, `m1` the fitted outcomes under control and treatment.

## Reproduce the study

Use make, R 4.5.2 with PNG support, and Node.js 24 or later. See [environment.lock](../environment.lock).

```sh
make all
```

This runs the simulations, redraws the figures and runs the checks. `make test` runs the tests without rerunning the study.

## Run the tests

Use R and Node.js to run `make test` from the checkout root.
