# AIPW inference at equal predictive loss

## Question and estimand

Which aspects of nuisance prediction can a scorecard miss when the target is an average treatment effect? The study first changes the signs of fixed outcome prediction errors on finite support. It then refits candidate models and compares inference after independent validation, including an extension with continuous covariates. The target is the population ATE $\tau=E[m_1(X)-m_0(X)]$, where $m_a(x)=E[Y(a)\mid X=x]$. Treatment is Bernoulli conditional on the simulated covariates and independent of the outcome noise. The designs satisfy consistency, conditional exchangeability and positivity by construction. [Fixed design](../validation/fixed_strata.csv) · [Refit design](../validation/refit_support.csv) · [Continuous design](../validation/refit_continuous_selection.csv)

## Fixed models and exact moments

Write $g_a$ for a working outcome regression, $q$ for a working propensity, and $e=P(A=1\mid X)$ for the true propensity. The unnormalized AIPW score is

$$
\psi(O;g,q)=g_1(X)-g_0(X)+\frac{A[Y-g_1(X)]}{q(X)}-\frac{(1-A)[Y-g_0(X)]}{1-q(X)}.
$$

Let $d_{ax}=g_a(x)-m_a(x)$ and $w_x=P(X=x)$. Conditioning on $X=x$ gives

$$
E[\psi\mid X=x]-(m_1(x)-m_0(x))
=\left(1-\frac{e_x}{q_x}\right)d_{1x}
+\left(\frac{1-e_x}{1-q_x}-1\right)d_{0x}
=(q_x-e_x)\left(\frac{d_{1x}}{q_x}+\frac{d_{0x}}{1-q_x}\right).
$$

The bias $B$ of the average score is the sum of these terms multiplied by $w_x$. The exact term vanishes if either working nuisance is correct. With mean-zero independent outcome noise $\epsilon$, the expected squared loss in cell $(x,a)$ is $\operatorname{Var}(\epsilon)+d_{ax}^2$. Holding $|d_{ax}|$ fixed preserves this population risk and its factual average. Realized squared errors contain the cross term $-2\epsilon d_{ax}$, so sample MSE can differ across sign patterns even on the same outcomes. Holding $q_x$ fixed preserves the population Brier risk $e_x(1-e_x)+(q_x-e_x)^2$ in every stratum. For fixed magnitudes, the absolute bias satisfies the sharp bound

$$
B_{\max}=\sum_x w_x|q_x-e_x|\left(\frac{|d_{1x}|}{q_x}+\frac{|d_{0x}|}{1-q_x}\right).
$$

Set both arm signs equal to the sign of $q_x-e_x$ in every nonzero term to attain the bound. Negating both arms attains the opposite signed extreme. The attainable values between the extremes are the discrete biases from the allowable sign patterns. This is the familiar AIPW bias identity applied to a sign-constrained experiment. [Misspecification bias derivation](https://doi.org/10.1002/bimj.202100118) · [Earlier misspecification analysis](https://arxiv.org/abs/1711.09388) · [Algebra and enumeration checks](../analysis/fixed_study.R)

### Sharp bound at fixed total factual loss

One may know only the total excess factual outcome loss, rather than its allocation to the two arms and strata. Fix $e$ and $q$ in the open unit interval and write the excess loss as

$$
D=\sum_x w_x\{e_xd_{1x}^2+(1-e_x)d_{0x}^2\}.
$$

For positive-mass cells, take the coordinates of a vector to be $\sqrt{w_xe_x}d_{1x}$ and $\sqrt{w_x(1-e_x)}d_{0x}$. The bias is their inner product with the corresponding coefficients $\sqrt{w_x}(q_x-e_x)/(q_x\sqrt{e_x})$ and $\sqrt{w_x}(q_x-e_x)/((1-q_x)\sqrt{1-e_x})$. Cauchy–Schwarz gives

$$
|B|\leq\sqrt{DK},\qquad
K=\sum_x w_x(q_x-e_x)^2\left\{\frac{1}{e_xq_x^2}+\frac{1}{(1-e_x)(1-q_x)^2}\right\}.
$$

For an interior propensity $p$ write $\alpha_p(A,X)=A/p(X)-(1-A)/(1-p(X))$. Then $B=E[(\alpha_e-\alpha_q)d_{AX}]$ and $K=\|\alpha_e-\alpha_q\|_{L^2(P_{A,X})}^2$. The bound is the finite-support form of the Riesz representer remainder bound under the factual observation law. When $K>0$, the two error directions $d_{AX}=\pm\sqrt{D/K}(\alpha_e-\alpha_q)$ attain both endpoints. The largest bias separation at the same total excess loss and working propensity is $2\sqrt{DK}$. When $K=0$, every allowable outcome error gives zero bias. This larger class permits changes in the allocation of loss across cells. [Riesz representer formulation](https://arxiv.org/abs/1802.08667) · [Attainment checks](../validation/fixed_risk_bounds.csv)

The implementation normalizes the risk gradient on a log scale before multiplying by the square root of the excess MSE. This keeps the bound computable when the gradient overflows on its own. Finite-support score moments combine the working errors before adding outcome noise and center the arm means before computing dispersion. For ill-conditioned rowwise scores, the evaluator uses a compensated, rescaled weighted residual before the inverse-propensity division. [Numerical regression checks](../tests/fixed.R)

### Sharp bound in standard-error units

Assume $m_1-m_0=\tau$ is constant and both arm errors in stratum $x$ share a signed value $d_x$. With the unit-variance noise used here, the true-centered second moment is

$$
C=E[(\psi-\tau)^2]
=\sum_x w_x(1+d_x^2)\left(\frac{e_x}{q_x^2}+\frac{1-e_x}{(1-q_x)^2}\right).
$$

This follows because $\psi-\tau=(\epsilon-d_x)/q_x$ in the treated arm and $-(\epsilon-d_x)/(1-q_x)$ in the control arm. The moment $C$ is fixed under sign changes, so the score variance is $C-B^2$. For fixed $C$, the function $b\mapsto b/\sqrt{C-b^2}$ increases for $0\le b<\sqrt C$. Consequently the same aligned signs also maximize the magnitude of the standardized shift,

$$
\max_{\text{shared signs}}\left|\frac{\sqrt n B}{\sigma_\psi}\right|
=\frac{\sqrt n B_{\max}}{\sqrt{C-B_{\max}^2}}.
$$

The standardized result assumes shared within-stratum signs and constant effects. The absolute-bias bound above allows independent arm signs. Both bounds have independent finite-support checks. [Standardized bounds](../validation/shared_sign_bounds.csv) · [Scalar support calculations](../analysis/independent.R)

### Variance with heterogeneous effects

Let $\tau_x=m_1(x)-m_0(x)$ and $b_x=E[\psi\mid X=x]-\tau_x$. For errors shared across the arms, the constant-effect moment calculation extends as

$$
E[(\psi-\tau)^2]=\sum_x w_x E[(\psi-\tau_x)^2\mid X=x]
+\sum_x w_x(\tau_x-\tau)^2+2\sum_x w_x(\tau_x-\tau)b_x.
$$

The last term depends on the signs of the errors. In the two-stratum example, both sign choices have ATE $1$, factual MSE $1.04$ and zero total bias. Opposite covariances between local effects and bias give score variances **4.76** and **5.56**. Arm-specific signs can also change the score variance at fixed loss and bias, even with constant effects. [Heterogeneous support check](../validation/heterogeneous_signs.csv) · [Independent arm signs](../validation/fixed_arm_signs.csv)

### Simulation and coverage ablation

The fixed experiment uses four equally likely strata, unit Rademacher noise and three shared-arm sign patterns. Symmetric propensities and equal magnitudes give exact cancellation for `++++`, partial cancellation for `+++-`, and full reinforcement for `++--`. The good- and weak-overlap designs share the same cell means. Starting at the smallest sample size, both nuisance errors are scaled by $(250/n)^\alpha$, with $\alpha\in\{0,3/8,1/4,1/8\}$. Their product is fixed, faster than $n^{-1/2}$, of that order, or slower. This is a triangular-array perturbation of known nuisances. It isolates the second-order remainder studied in orthogonal-score estimation. [Fixed settings](../validation/fixed_config.csv) · [Orthogonal scores and cross-fitting](https://arxiv.org/abs/1608.00060)

For each overlap and sample size, all sign patterns and error rates share a multinomial draw on the finite joint support. The common draws align the coinciding smallest-sample designs and reduce Monte Carlo noise when comparing rates. This has exactly the distribution of scoring each observation individually. The simulated Wald interval is $\bar\psi\pm z_{.975}s_\psi/\sqrt n$, with $s_\psi$ the sample score SD. The simulation constructs $\psi-\tau$ at each support point before aggregation, then sums squared deviations from its sample mean using the observed frequencies. This preserves interval widths and coverage under a common effect shift even when the raw second moment is large. For the analytic reference, take a Gaussian estimator with mean $\tau+B$ and variance $\sigma_\psi^2/n$, and use fixed half-width $z_{.975}\sigma_\psi/\sqrt n$ based on the population score SD. Its coverage is

$$
C_N(B,\sigma)=\Phi\left(z_{.975}-\frac{\sqrt n B}{\sigma}\right)-\Phi\left(-z_{.975}-\frac{\sqrt n B}{\sigma}\right).
$$

With good overlap and fixed errors at **4,000** observations, the cancelling and reinforcing patterns cover in **95.25%** and **1.00%** of draws. Their paired gap is **94.25** percentage points (Monte Carlo SE **0.34** points). The reinforcing bias is **4.32** population standard errors, yielding **0.91%** coverage under the normal reference. [Paired counts](../validation/fixed_pairs.csv) · [Coverage and interval widths](../validation/fixed_coverage.csv)

The normal ablation first changes $B$ at the cancelling score SD, then changes the SD at the new bias. At the headline setting, these changes reduce reference coverage by **94.07** and **0.02** percentage points. Subtracting the exact signed bias on each of the same reinforcing draws, while keeping its original interval width, gives **95.50%** coverage directly in the simulation. [Normal ablation](../validation/normal_ablation.csv)

Marginal coverage MCSE is $\sqrt{\widehat p(1-\widehat p)/R}$ for $R$ repetitions. Paired coverage MCSE is the sample SD of the within-repetition coverage-indicator differences divided by $\sqrt R$. The archived counts let a reader reproduce both quantities. Wilson Monte Carlo intervals give context for zero-hit rows, where the marginal plug-in MCSE itself is zero. [Paired counts](../validation/fixed_pairs.csv) · [Wilson references](../validation/mc_intervals.csv) · [Simulation reporting framework](https://doi.org/10.1002/sim.8086)

### Critical product-rate limit

In the critical regime, write $q_{x,n}-e_x=k_x(250/n)^{1/4}$ and $d_{ax,n}=h_{ax}(250/n)^{1/4}$. Each nuisance error shrinks as $n^{-1/4}$ and their product shrinks as $n^{-1/2}$. Since the true propensities stay interior,

$$
\sqrt n B_n\longrightarrow\sqrt{250}\sum_x w_x k_x
\left(\frac{h_{1x}}{e_x}+\frac{h_{0x}}{1-e_x}\right),\qquad
\sigma_n^2\longrightarrow\sum_x w_x\left(\frac1{e_x}+\frac1{1-e_x}\right).
$$

The variance limit uses the fixed designs’ constant effects and unit noise variance. Finite support and fixed positive overlap bound the triangular-array scores for large $n$. Hence the limiting standardized shift substituted into the normal coverage expression gives the limit of Wald coverage. The validation table compares this limit with a large-$n$ calculation for the same finite design. [Critical-rate checks](../validation/fixed_critical_limit.csv)

![Fixed-model coverage by overlap, nuisance-error rate and sign pattern.](../validation/rate-grid.png)

<sub>Observed coverage across the fixed-model grid. The reference line marks the nominal level.</sub>

## Cross-fitted nuisance models

Let $U,V$ be independent equiprobable signs, $e(U)=1/2+sU$ and $Y=bU+cV+\tau A+\epsilon$. The overlap parameter $s$ and signal coefficients are in the published design table. The candidate **U-only** fits arm-specific group means on $U$, and **V-only** fits them on $V$. Both fit the same pooled propensity. The correctly specified benchmark uses all $(U,V)$ cells for both nuisances. Each repetition fits all three candidates in two folds, scoring each fold using the other fold’s fit. Fit on counts is exact for the sample group means and binomial totals. Half-count smoothing keeps the fitted propensities interior, and an empty outcome cell falls back to its arm mean or the pooled mean if the arm is empty. The simulation uses an algebraic location shift of treated outcomes before scoring, then adds it back to the estimate. Standard errors use weighted squared deviations about each replication’s sample mean. [Design table](../validation/refit_parameters.csv) · [Training and scores](../R/refit.R)

The population fits under the two restricted classes are

$$
g_a^{(U)}=bU+a\tau,\qquad g_a^{(V)}=cV+a\tau+2bs(2a-1),\qquad q=1/2.
$$

Given $A=a$, the mean of $U$ is $2s(2a-1)$ and its variance is $1-4s^2$. The factual MSEs are therefore $1+c^2$ for U-only and $1+b^2(1-4s^2)$ for V-only. Choosing $c=b\sqrt{1-4s^2}$ makes them equal. The Brier losses are identical because the propensity model is shared. U-only’s error is $-cV$ in both arms, so its signed bias is proportional to $E[UV]=0$. V-only’s errors are $b[2s(2a-1)-U]$, always opposite in sign to $U$. They align with $q-e=-sU$, give bias $4bs$ and attain the absolute-bias bound for their own cell magnitudes. The perturbation multiplies $c$ by a declared factor to move away from exact risk calibration. [Exact limits](../validation/refit_population.csv) · [Perturbation results](../validation/refit_perturbed.csv)

### First-order variance after refitting

For U-only, let $p_u=P(U=u)$ and $e_u=P(A=1\mid U=u)$. The derivative of $E[\psi]$ with respect to the treated outcome group mean is $p_u(1-e_u/q)$. The influence function of that mean is $A\mathbf 1(U=u)(Y-g_1(u))/(p_u e_u)$. Their product adds to the direct score’s treated residual coefficient $1/q$ and changes it to $1/e_u$. The control derivative is $p_u[(1-e_u)/(1-q)-1]$, so the control coefficient becomes $-1/(1-e_u)$. With equal fold sizes, each half supplies the training contribution for the other half. A pooled propensity derivative contributes zero because the arm residuals are centered. For V-only, $P(A=1\mid V)=q$ makes the outcome derivatives vanish within its fitted groups. Its pooled propensity derivative also vanishes.

The two restricted population scores in the calibrated design have the same naive SD, $2\sqrt{1+c^2}$. The U-only refit instead has first-order SD $2\sqrt{(1+c^2)/(1-4s^2)}$. The V-only refit retains score SD $2\sqrt{1+b^2(1-4s^2)}$ but has nonzero bias. The correctly specified benchmark has first-order SD $2/\sqrt{1-4s^2}$. Thus the limiting standardized drift in V-only is $\sqrt n(4bs)/\sigma_{\mathrm{IF},V}$, while U-only’s problem is an underestimated interval width. Numerical derivatives of atom reweightings verify the influence calculation. The exact first-order widths in the simulation are truth-based diagnostics. [Influence-function tests](../tests/refit.R) · [Exact and empirical dispersion](../validation/refit_population.csv)

For a feasible variance comparison, estimate $e_u$ from the opposite fold with the same half-count smoothing used in the study. Let $\psi_q$ be the original pooled-propensity score, $\psi_e$ its group-propensity counterpart, and $\Delta=\psi_e-\psi_q$ the training contribution. The point estimate remains the sample-size weighted average of the original scores. An observation in fold $j$ gets direct score $\psi_q$ and training contribution $(n_{-j}/n_j)\Delta$, because its fold trains the nuisance fit for the opposite fold. At equal sizes this is $\psi_e$. With first-fold share $\lambda=n_1/n$, the combined first-order variance on the score scale is

$$
\operatorname{Var}(\psi_e)+\frac{(1-2\lambda)^2}{\lambda(1-\lambda)}\operatorname{Var}(\Delta).
$$

This follows by taking the fold-size weighted average of the two variances, since the weighted mean of the training multipliers is one. The feasible interval uses the sample SD of the corresponding fold-specific influence scores divided by $\sqrt n$. The oracle uses the population quantities in the expression above. For an estimator that already uses the grouped propensity, the outcome training derivative vanishes within each fitted group, and no fold-weight correction is needed. [Feasible and oracle coverage](../validation/refit_summary.csv) · [Variance under working-model misspecification](https://academic.oup.com/biometrics/article/81/2/ujaf054/8124911)

The propensity-only comparator keeps the same outcome fits and uses the out-of-fold estimate of $e_u$ for both the point estimate and its standard error. Across **6,000** balanced-fold weak-overlap draws at **4,000** observations, the U-only average score SE is **0.03174**, and the empirical estimator SD is **0.05915**. The original score interval covers in **4,241 (70.68%)**, the variance-only interval in **5,696 (94.93%)**, and the group-propensity interval in **5,680 (94.67%)**. With balanced folds the latter two intervals use identical widths and differ only in their centers. With unequal folds the variance-only interval incorporates the training multiplier for the pooled estimator. [Paired refit results](../validation/refit_summary.csv)

### Empirical sandwich and full-refit bootstrap

For the U-only group means, the pooled-propensity population score reduces to the g-computation functional $E[g_1(U)-g_0(U)]$ along every regular perturbation common to both folds. The residual terms have zero expectation in each arm given $U$. The empirical sandwich evaluates the fold-specific influence calculation at the full-sample empirical law. It uses full-sample arm means and unsmoothed group and pooled propensities. This calculation requires both arms in each group. [Derivative checks](../tests/bootstrap.R) · [Variance under misspecification](https://arxiv.org/abs/2404.16166)

For the bootstrap, hold the original fold sizes and membership pools fixed. Resample observations with replacement within each fold, refit both the pooled propensity and the U-only outcome regressions, and recompute the cross-fitted estimate. Use the SD of the bootstrap estimates with the usual normal cutoff and the original cross-fitted center. The four larger scenarios use **399** bootstrap draws per replication and **1,000** paired repetitions. For weak overlap at $n=4{,}000$ with balanced folds, the sandwich and bootstrap each cover in **948** draws. They disagree on **8** draws, giving a paired difference of **0.00** percentage points with a Monte Carlo SE of **0.28** points. [Interval summaries](../validation/refit_bootstrap.csv) · [Joint counts](../validation/refit_interval_pairs.csv) · [Benchmark code](../analysis/refit_bootstrap.R)

| Overlap, sample size and split | Score hits | Variance-only hits | Sandwich hits | Bootstrap hits | Sandwich/boot. disagreements |
| --- | ---: | ---: | ---: | ---: | ---: |
| Better, 4,000, 50/50 | 926 | 959 | 956 | 959 | 7 |
| Weaker, 1,000, 50/50 | 730 | 960 | 947 | 951 | 10 |
| Weaker, 4,000, 50/50 | 717 | 951 | 948 | 948 | 8 |
| Weaker, 4,000, 80/20 | 477 | 939 | 939 | 936 | 9 |

The sparse weak-overlap scenario uses **100** observations with an **80/20** split, **100** replications and **199** bootstrap resamples per replication. The sandwich is unavailable in **3** replications with a missing arm within a group. It covers in **84/97** available replications. The bootstrap covers in **90/100**. At least one training-fold outcome fit uses the empty-cell fallback in **73/100** original replications and **17,801/19,900 (89.45%)** within-fold bootstrap refits. These are fallback frequencies with an interval still computable in the bootstrap. Each method reports interval availability, and paired comparisons use replications on which both intervals are available. [Sparse benchmark and denominators](../validation/refit_bootstrap.csv) · [Pairwise available counts](../validation/refit_interval_pairs.csv)

### Overlap with a fixed outcome signal

The main calibrated comparison changes the outcome coefficient $c$ with $s$ to equalize limiting factual MSE. To vary overlap alone, set $c=b\sqrt{1-4(0.20)^2}$ for both designs, keeping $b$, $\tau$, the covariates and the noise law fixed. The two designs share the same covariate, noise and uniform assignment draws. Treatment changes when the common uniform lies between the two propensity thresholds. This leaves the U-only limiting factual MSE at **1.0084** in both designs. V-only's risk is **1.0084** with better overlap and **1.002944** with weaker overlap. [Paired overlap design and results](../validation/refit_fixed_signal_overlap.csv)

At **4,000** observations across **6,000** paired repetitions, ordinary prespecified U-only coverage changes from **93.12%** to **70.75%**, a paired weak-minus-better difference of **−22.37** percentage points (Monte Carlo SE **0.64** points). The variance-only intervals cover in **95.22%** and **94.83%**, with mean widths **0.1363** and **0.2332**, respectively. The eligibility subsets may differ across overlap settings. Cross-overlap paired differences use the full matched repetitions. [Coverage, interval width and paired error](../validation/refit_fixed_signal_overlap.csv)

### Sensitivity to the near-tie rule

Each repetition uses a separate validation draw. The two fold-fitted models’ factual MSE and Brier losses are evaluated on that draw separately and averaged with fold-size weights. A near tie means each absolute loss difference is within its declared tolerance. Because U-only and V-only share propensity fits, the Brier tolerance always holds for that pair. The reported tie frequency is a property of this experiment, with a known omitted-feature structure and a fixed validation size. Coverage is reported for all draws and conditional on the near-tie draws, with Monte Carlo differences paired within each subset. [Paired refit results](../validation/refit_summary.csv)

The sensitivity run holds the two estimation folds fixed within each replicate and varies the size of a separate validation draw and the factual MSE tolerance. Smaller holdouts are nested within the larger ones. This run uses seed **20261204**, separate from seed **20261203** in the main refit grid. At better overlap and **4,000** estimation observations with matching validation settings, the two runs yield **59.75%** and **60.85%** near ties, respectively. Among the main grid near ties, U-only covers in **92.63%** and V-only in **28.95%**, a paired gap of **63.68** percentage points (Monte Carlo SE **0.91** points). The sensitivity table reports conditional coverage and a paired Monte Carlo error when at least two qualifying pairs are available. The policy that chooses the lower held-out MSE, with U-only winning an exact tie, covers in **3,667/6,000 (61.12%)** across all main-grid draws at that setting and **2,216/3,651 (60.70%)** among near ties. [Near-tie sensitivity](../validation/refit_sensitivity.csv) · [Selection results](../validation/refit_summary.csv)

The main grid consumes one seeded stream. The `rng_grid_index` column records each scenario's position. To replay a single archived setting, `replay_refit_summary()` redraws the count matrices through that position and fits only the target scenario. From the repository root, source `R/refit.R` and `analysis/refit_study.R` in R, then run `replay_refit_summary("good", 4000L)` to reproduce the **3,651** near ties above. [Replay implementation](../analysis/refit_study.R) · [Replay regression](../tests/refit_grid.R)

![Coverage after refitting, conditional on the declared validation-loss tolerances.](../validation/refit.png)

<sub>Coverage as a function of estimation sample size, restricted to near-tied pairs.</sub>

### Binary effect modification after refitting

A second refit experiment sets $\tau(U)=\tau+\eta U$ and keeps the population ATE equal to $\tau$. The U-only regression still conditions on the treatment predictor and the effect modifier. For V-only, the coefficient of the omitted $U$ is $b$ in controls and $b+\eta$ in treated subjects. Set

$$
c^2=(1-4s^2)\frac{b^2+(b+\eta)^2}{2}
$$

to preserve equal limiting factual MSE across the two candidates. The V-only bias is $2s(2b+\eta)$ and the U-only bias is zero. The corrected U-only score retains the conditional effect difference and changes the residual weights to use the estimated group propensity. Its first-order variance is $\eta^2+(1+c^2)/(1/4-s^2)$. The weak-overlap example illustrates both mechanisms in the presence of effect modification. [Heterogeneous refit results](../validation/refit_heterogeneous.csv)

### Separate propensity fits with equal Brier risk

For this sensitivity check, set $e(U,V)=1/2+s(U+V)$ and $Y=bU+cV+A(\tau+\gamma UV)+\epsilon$. Each restricted candidate fits its propensity as well as both outcome regressions on its own covariate. By symmetry, the limiting predictions $q_U=1/2+sU$ and $q_V=1/2+sV$ have identical Brier risk $1/4-s^2$. Let $D=1/4-s^2$ and $K=1-s^2/D$. Averaging the conditional variances using $E[V\mid U=u,A=a]=(2a-1)s/[1/2+(2a-1)su]$ gives the factual MSE difference (U-only minus V-only)

$$
(c-b)\{(c+b)K+2\gamma(s+s^3/D)\}.
$$

Set $\gamma=c/s$ and $b=-c-2\gamma(s+s^3/D)/K$. The first choice cancels the U-only bias $(cs-\gamma s^2)/D$, and the second equalizes factual prediction risk. The V-only bias is $(bs-\gamma s^2)/D$. In the archived design, both limiting MSEs are **1.0213** and both limiting Brier risks are **0.21**. Fitted population propensities span **0.30–0.70** for both restricted candidates, while the true range is **0.10–0.90**. [Design and exact moments](../validation/refit_independent_population.csv) · [Calibration tests](../tests/refit.R)

With **4,000** estimation observations and **2,000** independent validation observations, **2,923/6,000 (48.72%)** fail the MSE gate and **2,562/6,000 (42.70%)** fail the Brier gate at the declared tolerances. Among **1,755** passing both, ordinary Wald intervals cover in **1,669** U-only runs and **0** V-only runs. The latter has a Wilson Monte Carlo upper bound of **0.218%**. The fully specified benchmark covers in **1,663** of those paired runs. [Results by validation gate](../validation/refit_independent_propensity.csv)

### Equal prediction risks with two biased scores

Changing $\gamma$ while resetting $b=-c-2\gamma(s+s^3/D)/K$ keeps both candidates' limiting risks equal to each other and changes both signed biases. At $\gamma=0.25$ the common factual MSE is **1.03135**, the common Brier risk is **0.21**, and the U-only and V-only biases are **−0.00952** and **−0.22577**. At **40,000** observations, reusing the same atom counts for $\gamma=0.20$ and $\gamma=0.25$, the U-only Wald interval covers in **5,704/6,000 (95.07%)** and **5,193/6,000 (86.55%)**. The paired change is **−8.52** percentage points (Monte Carlo SE **0.46** points). These comparisons use all paired draws. The dual-loss gate can select different subsets under the two settings. [Population calibration](../validation/refit_independent_nonzero_population.csv) · [Paired perturbation](../validation/refit_independent_nonzero_bias.csv)

### Selection with continuous covariates

Take independent $U,V\sim\operatorname{Unif}[-1,1]$, $e(U)=1/2+sU$, and $Y=bU+cV+\tau A+\epsilon$ with independent unit Rademacher noise. Each candidate fits a separate linear regression by treatment arm on one covariate. Both use the same pooled treatment probability. Because $E[U\mid A=a]=(2a-1)2s/3$ and $\operatorname{Var}(U\mid A=a)=1/3-4s^2/9$, choosing $c=b\sqrt{1-4s^2/3}$ gives both candidates the same population factual MSE, $1+c^2/3$. Their limiting ATE biases are $0$ and $4bs/3$. The validation rule chooses the smaller factual MSE, with U-only winning an exact tie. The two fold-fitted predictions are evaluated on a fresh validation sample and their empirical losses are averaged before selection. [Continuous design and results](../validation/refit_continuous_selection.csv) · [Implementation](../analysis/continuous_refit.R)

At **4,000** estimation and **2,000** validation observations under weaker overlap, the MSE rule chooses V-only in **991/2,000** draws. The selected interval covers in **990/2,000 (49.50%)** versus **1,839/2,000 (91.95%)** for prespecified U-only, a paired change of **−42.45** percentage points (Monte Carlo SE **1.16** points). Among the **1,117** validation near ties, the selected interval covers in **546 (48.88%)**. The scenarios vary overlap and estimation size with the same calibrated family and choice rule. [Continuous selection results](../validation/refit_continuous_selection.csv)

### Continuous refit variance and matched random selection

Write $h=(1,Z)^\top$ for the regressor vector of one candidate, $\mu=E[h]$, and $M_a=E[\mathbf 1(A=a)hh^\top]$. Let $g_a=h^\top\beta_a$ be the arm-specific population least-squares fit. The pooled-propensity score functional is $T=\mu^\top(\beta_1-\beta_0)$ because each arm regression has an intercept and its residual has zero mean in that arm. For equal folds, local changes to the fitted regressions contribute the same first-order term as in the full-sample functional. The influence function is

$$
h^\top(\beta_1-\beta_0)-T+A\mu^\top M_1^{-1}h(Y-g_1)-(1-A)\mu^\top M_0^{-1}h(Y-g_0).
$$

The sandwich substitutes empirical moments from the pooled estimation sample for this formula and keeps the original cross-fitted point estimate. In the uniform design, let $L=1+c^2/3$. The two ordinary score variances equal $4L$. The first-order variance for U-only is $4L/(1-4s^2/3)$, obtained from the $(1,1)$ entries of $M_1^{-1}$ and $M_0^{-1}$ and the constant residual variance $L$. The V-only first-order variance equals $4L$ because treatment is independent of $V$. For bias $B$, first-order SD $\sigma_{\mathrm{IF}}$ and interval-scale SD $\sigma_{\mathrm{int}}$, the marginal Gaussian coverage reference is

$$
\Phi\!\left(\frac{z_{.975}\sigma_{\mathrm{int}}-\sqrt n B}{\sigma_{\mathrm{IF}}}\right)
-\Phi\!\left(\frac{-z_{.975}\sigma_{\mathrm{int}}-\sqrt n B}{\sigma_{\mathrm{IF}}}\right).
$$

Use the population score SD for the ordinary width or the first-order SD for the sandwich reference. At the weak-overlap setting above, the U-only normal references are **91.35%** and **95.00%**, compared with **91.95%** and **95.30%** in simulation. The sandwich increases the U-only mean SE from **0.03183** to **0.03634**, against an empirical estimator SD of **0.03593**. [Variance and coverage references](../validation/refit_continuous_comparators.csv) · [Numerical differentiation and integration checks](../tests/continuous.R)

For comparison, match the fraction $p$ of draws in which the MSE rule chooses V-only, then choose it independently of both fitted models and both coverage outcomes with probability $p$. If $H_U,H_V$ are the two coverage indicators, the expected coverage of this matched rule is $(1-p)E[H_U]+pE[H_V]$. The expected value also equals averaging over random permutations of the observed model choices across the repetitions in the declared subset. The paired Monte Carlo error for the gap from MSE selection uses the sample SD of $(I_V-\widehat p)[(H_V-H_U)-\overline{H_V-H_U}]$ divided by the square root of the number of draws, with $I_V$ the actual MSE choice. [Matched comparison and paired errors](../validation/refit_continuous_comparators.csv)

In the same **2,000** weak-overlap repetitions, the ordinary interval gives **49.50%** after MSE selection versus **49.16%** under matched random selection, a gap of **0.34** percentage points (Monte Carlo SE **0.45** points). For sandwich intervals, the corresponding results are **51.10%** and **50.80%**. Correcting dispersion in the prespecified U-only model has a different effect from selecting between a centered candidate and a biased one. [Selection comparators](../validation/refit_continuous_comparators.csv)

When one interval is unavailable, each candidate's coverage uses its own available denominator. Coverage after MSE selection uses the replications in which the chosen interval is available. Operational coverage divides the same hit count by all attempted replications. The matched random expectation and its paired gap use the subset on which both intervals are available, with the MSE choice frequency calculated on that subset. In the sparse spline check with **100** attempted replications, the selected sandwich covers in **44/78** available cases. On the common-availability subset it covers in **29/56**. [Sparse selection denominators](../validation/refit_sparse_selection.csv)

### Selection between nonlinear outcome models

With independent uniform $U,V$ on $[-1,1]$, let $e(U)=\operatorname{logit}^{-1}[2.6U+0.55\sin(\pi U)]$ and

$$
Y=0.35[U+0.45\sin(2\pi U)]+c\cos(\pi V)+\tau A+\epsilon.
$$

The candidates fit arm-specific natural cubic splines on either U or V. Both use a pooled propensity. The interior knots are $-0.5,0,0.5$ with boundary knots at $-1,1$. The outcome signals $c=0.13$ and $c=0.30$ are prespecified and give different limiting factual risks. Population projections and biases are evaluated by deterministic midpoint quadrature, with a grid-doubling check. The sandwich uses the continuous influence function above with the spline regressor vector for $h$. The two signal settings reuse latent draws, keep the validation rule fixed, and record rank fallbacks and unavailable intervals. [Nonlinear design and output](../validation/refit_nonlinear_selection.csv) · [Population and fit checks](../tests/nonlinear.R) · [Causal model-selection benchmark](https://arxiv.org/abs/2302.00370)

In **1,200** draws per setting with **2,000** estimation and **2,000** independent validation observations, the larger signal favors V-only in population MSE (**1.02287** versus **1.05090**). MSE selects V-only in **1,191/1,200** draws. The selected sandwich interval covers **1.00%** versus **93.17%** for prespecified U-only, and the matched random rule yields **0.95%** expected coverage. At the smaller signal the selected sandwich interval covers **77.50%**, versus **93.33%** for prespecified U-only. Both settings have zero rank fallbacks or unavailable intervals in the archived draws. Coverage is relative to the known simulated ATE. [Nonlinear selection, coverage and failure rates](../validation/refit_nonlinear_selection.csv)

### Expanding the spline candidate set

Replay the higher-signal design on the same **1,200** draws, adding an arm-specific additive spline on both U and V to the two original candidates. Keep the pooled propensity, estimator and independent MSE rule fixed. With the two original candidates, the selected sandwich interval covers in **12/1,200 (1.00%)**. With the expanded set it covers in **980/1,200 (81.67%)**, a paired gain of **80.67** percentage points (Monte Carlo SE **1.15** points). The two-variable candidate is selected in **1,056/1,200** draws. Prespecifying that candidate gives **1,113/1,200 (92.75%)** sandwich coverage. [Paired candidate-set comparison](../validation/refit_nonlinear_expanded.csv)

### Screening propensity predictions before selecting by outcome MSE

In a separate design, let U, V and W be independent uniforms on $[-1,1]$. The assignment logit is $1.4U+0.50\sin(\pi U)+k[1.1V-0.40\sin(\pi V)]$. The outcome is

$$
Y=0.38\sin(\pi U)+0.40[V+0.30\cos(\pi V)]+0.80\cos(\pi W)
+A(1+0.30U-0.20V)+\epsilon.
$$

The ATE is one under the centered covariate law. U and V affect assignment and outcomes, and W is prognostic. The candidates use two variables each: UV, UW and VW. They fit arm-specific additive splines and logistic propensities with linear and sine terms on the included pair, using predictions clipped to $[0.01,0.99]$. The prespecified UV reference uses the measured adjustment set in this design. The feasible screen keeps candidates within **0.005** Brier loss of the held-out minimum, then chooses the smallest held-out factual MSE. The screen uses observed treatments and outcomes on the validation sample. All policies report cross-fitted ordinary score intervals. [Policy and coverage table](../validation/refit_brier_screen.csv) · [Implementation](../analysis/selection_strategies.R)

With $k=1$, unrestricted MSE chooses UV in **0/1,000** draws, compared with **868/1,000** for the Brier-screened MSE rule. Coverage is **76.40%** and **93.10%**, with a paired gain of **16.70** percentage points (Monte Carlo SE **1.30** points). The prespecified UV model covers **95.50%**. With $k=0.25$, the screen chooses UV in **0/1,000** draws. Coverage is **91.90%** and **92.60%**, a paired gain of **0.70** points (Monte Carlo SE **0.26** points). The usefulness of the fixed Brier tolerance depends on how much treatment predictability is lost by omitting an adjustment variable. [Assignment-strength comparison](../validation/refit_brier_screen.csv)

### Semi-synthetic check with Canadian metropolitan covariates

The empirical joint distribution uses the 2019 employment and participation rates for **33** whole Canadian census metropolitan areas from Statistics Canada. Draw covariate pairs uniformly with replacement. Center each rate at the unweighted cross-area mean and scale by its largest absolute deviation. The two rates have a Pearson correlation of **0.9837** in the equally weighted fixture. Let $U$ and $V$ be the resulting employment and participation covariates. Treatment and outcomes follow the same synthetic equations as in the continuous experiment. The treatment probability is $1/2+sU$. [Frozen covariates and source licence](../data/README.md) · [Archived table](https://www150.statcan.gc.ca/t1/tbl1/en/tv.action?pid=1410009601)

Calibration uses the empirical covariate law and the known synthetic treatment weights. Write $R_{U\mid V}$ for the factual squared residual of projecting $U$ onto $(1,V)$ separately in each arm, averaged over both arms under their true probabilities. Define $R_{V\mid U}$ analogously. Setting $c=b\sqrt{R_{U\mid V}/R_{V\mid U}}$ equalizes the limiting outcome MSE of the two restricted regressions. In this design both MSEs are **1.000379**, and the shared population Brier risk is **0.25**. The two limiting ATE biases are **−0.00034** and **0.00472**. [Population calibration and interval comparisons](../validation/refit_semisynthetic_selection.csv)

At **4,000** estimation and **2,000** independent validation observations, **1,993/2,000 (99.65%)** pass the declared near-tie rule. For MSE selection, the simulated hit rates are **90.40%** with ordinary score intervals and **93.55%** with sandwich intervals. The corresponding matched-random expected coverage estimates are **90.55%** and **93.92%**. The sandwich difference is **−0.37** percentage points (Monte Carlo SE **0.15** points). The observed data supply only the two covariates. Assignment and outcomes, including the ATE, come from the simulation. [Semi-synthetic results](../validation/refit_semisynthetic_selection.csv) · [Selection code](../analysis/semisynthetic_refit.R)

## Reporting near-tied validation losses

Keep the target population, estimand and evaluation folds fixed. Report the loss differences and tolerances alongside both ATE estimates, intervals and each fold's estimate and fitted overlap. Disagreement across candidates shows sensitivity to the choice of nuisance model.

In the separate weak-overlap reporting example, the first replicate passing the loss rule gives MSE **1.0061** and **1.0085**. The Brier loss is **0.2502** for both. Both models score the same folds and share a pooled propensity fitted on the opposite fold. A one-point fitted range within each fold here reflects that pooling. [Reporting example](../validation/reporting_example.csv)

| Candidate | Fold 1 ATE | Fold 1 fitted $q$ | Fold 2 ATE | Fold 2 fitted $q$ | Pooled ATE (95% Wald interval) |
| --- | ---: | ---: | ---: | ---: | ---: |
| U-only | 1.159 | 0.488 | 0.749 | 0.480 | 0.954 [0.891, 1.016] |
| V-only | 1.212 | 0.488 | 1.070 | 0.480 | 1.141 [1.079, 1.203] |

The simulation's true propensities range from **0.080 to 0.920**. On the same scored observations, the out-of-fold U-group fits range from **0.087 to 0.920** and **0.063 to 0.907** in the two folds. Using the group fit for the variance alone gives **0.954 [0.833, 1.075]**. Using it for both the center and the standard error gives **0.960 [0.840, 1.081]**. The grouped ranges show the imbalance concealed by the pooled fits. [Fold diagnostics and intervals](../validation/reporting_example.csv)

The experiments use synthetic treatments and outcomes with prespecified nuisance classes. The semi-synthetic case concerns a highly correlated regional covariate pair and a linear prediction class. The nonlinear case uses one fixed-knot spline family and a known assignment mechanism. Near-tie rates in actual policy analyses or under other learners remain open. Real validation scores can flag candidates for a sensitivity comparison, while recovering the signed error requires additional assumptions or known truth. [Validation index](../validation/README.md)

## Prior work

Predictive loss and causal accuracy have been compared in settings with refitted learners and partial linear scores. Existing AIPW implementations also accept external nuisance predictions. The distinct study here keeps the factual prediction loss fixed cell by cell in the finite-support experiment, derives the attainable standardized shift for that family, then examines bias and variance under explicitly restricted refits. [Predictive error and causal inference](https://arxiv.org/html/2609.00071v3) · [Causal model-selection benchmark](https://arxiv.org/abs/2302.00370) · [Rate-double-robust falsification](https://arxiv.org/abs/2306.10590) · [AIPW nuisance inputs](https://yqzhong7.github.io/AIPW/reference/AIPW_nuis.html) · [DoubleML coverage examples](https://docs.doubleml.org/doubleml-coverage/irm/irm.html)
