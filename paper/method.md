# AIPW inference at equal predictive loss

## Question and estimand

Which aspects of nuisance prediction can a scorecard miss when the target is an average treatment effect? This study uses two finite-support designs. The first changes only the signs of fixed outcome-model errors. The second refits prespecified candidate classes and measures how often independent validation losses are close. The target is the population ATE $\tau=E[m_1(X)-m_0(X)]$, where $m_a(x)=E[Y(a)\mid X=x]$. Treatment is Bernoulli conditional on the simulated covariates and independent of the outcome noise. The designs satisfy consistency, conditional exchangeability and positivity by construction. [Fixed design](../validation/fixed_strata.csv) · [Refit design](../validation/refit_support.csv)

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

The bias $B$ of the average score is the sum of these terms multiplied by $w_x$. The exact term vanishes if either working nuisance is correct. With mean-zero independent outcome noise $\epsilon$, the expected squared loss in cell $(x,a)$ is $\operatorname{Var}(\epsilon)+d_{ax}^2$. Holding $|d_{ax}|$ fixed preserves cell loss and the factual overall loss. Holding $q_x$ fixed preserves the propensity Brier loss $e_x(1-e_x)+(q_x-e_x)^2$ in every stratum. For fixed magnitudes, the absolute bias satisfies the sharp bound

$$
B_{\max}=\sum_x w_x|q_x-e_x|\left(\frac{|d_{1x}|}{q_x}+\frac{|d_{0x}|}{1-q_x}\right).
$$

Set both arm signs equal to the sign of $q_x-e_x$ in every nonzero term to attain the upper endpoint. Negating both arms attains the lower endpoint. This is the familiar AIPW bias identity applied to a sign-constrained experiment. [Misspecification bias derivation](https://doi.org/10.1002/bimj.202100118) · [Another derivation and cancellation example](https://doi.org/10.3758/s13428-026-02999-x) · [Algebra and enumeration checks](../validation/fixed_checks.csv)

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

When $K>0$, set $d_{1x}=\pm\sqrt{D/K}(q_x-e_x)/(e_xq_x)$ and $d_{0x}=\pm\sqrt{D/K}(q_x-e_x)/((1-e_x)(1-q_x))$ with a common choice of sign. This attains the two endpoints and gives the largest bias separation, $2\sqrt{DK}$, between models with the same total excess loss and working propensity. When $K=0$, every allowable outcome error gives zero bias. This larger class permits changes in the allocation of loss across cells. [Attainment checks](../validation/fixed_risk_bounds.csv)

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

The standardized result assumes shared within-stratum signs and constant effects. The absolute-bias bound above allows independent arm signs. Both bounds have independent finite-support checks. [Standardized bounds](../validation/shared_sign_bounds.csv) · [Reference moments](../validation/score_reference.csv)

### Variance with heterogeneous effects

Let $\tau_x=m_1(x)-m_0(x)$ and $b_x=E[\psi\mid X=x]-\tau_x$. For errors shared across the arms, the constant-effect moment calculation extends as

$$
E[(\psi-\tau)^2]=\sum_x w_x E[(\psi-\tau_x)^2\mid X=x]
+\sum_x w_x(\tau_x-\tau)^2+2\sum_x w_x(\tau_x-\tau)b_x.
$$

The last term depends on the signs of the errors. In the two-stratum example, both sign choices have ATE $1$, factual MSE $1.04$ and zero total bias. Opposite covariances between local effects and bias give score variances **4.76** and **5.56**. Arm-specific signs can also change the score variance at fixed loss and bias, even with constant effects. [Heterogeneous support check](../validation/heterogeneous_signs.csv) · [Independent arm signs](../validation/fixed_arm_signs.csv)

### Simulation and coverage ablation

The fixed experiment uses four equally likely strata, unit Rademacher noise and three shared-arm sign patterns. Symmetric propensities and equal magnitudes give exact cancellation for `++++`, partial cancellation for `+++-`, and full reinforcement for `++--`. The good- and weak-overlap designs share the same cell means. Starting at the smallest sample size, both nuisance errors are scaled by $(250/n)^\alpha$, with $\alpha\in\{0,3/8,1/4,1/8\}$. Their product is fixed, faster than $n^{-1/2}$, of that order, or slower. This is a triangular-array perturbation of known nuisances. It isolates the second-order remainder studied in orthogonal-score estimation. [Fixed settings](../validation/fixed_config.csv) · [Orthogonal scores and cross-fitting](https://arxiv.org/abs/1608.00060)

For each overlap and sample size, all sign patterns and error rates share a multinomial draw on the finite joint support. The common draws align the coinciding smallest-sample designs and reduce Monte Carlo noise when comparing rates. This has exactly the distribution of scoring each observation individually. The simulated Wald interval is $\bar\psi\pm z_{.975}s_\psi/\sqrt n$, with $s_\psi$ the sample score SD. For the analytic reference, take a Gaussian estimator with mean $\tau+B$ and variance $\sigma_\psi^2/n$, and use fixed half-width $z_{.975}\sigma_\psi/\sqrt n$ based on the population score SD. Its coverage is

$$
C_N(B,\sigma)=\Phi\left(z_{.975}-\frac{\sqrt n B}{\sigma}\right)-\Phi\left(-z_{.975}-\frac{\sqrt n B}{\sigma}\right).
$$

The normal ablation first changes $B$ at the cancelling score SD, then changes the SD at the new bias. This comparison allocates the approximation’s loss in that order. At the headline sample size, these losses are about **94.07** and **0.02** percentage points. Subtracting the exact signed bias on each of the same reinforcing draws, while keeping its original interval width, gives **95.50%** coverage. This second comparison operates on the Monte Carlo draws and uses no normal approximation to the estimator’s sampling distribution. [Normal ablation](../validation/normal_ablation.csv) · [Coverage and interval widths](../validation/fixed_coverage.csv)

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

Let $U,V$ be independent equiprobable signs, $e(U)=1/2+sU$ and $Y=bU+cV+\tau A+\epsilon$. The overlap parameter $s$ and signal coefficients are in the published design table. The candidate **U-only** fits arm-specific group means on $U$, and **V-only** fits them on $V$. Both fit the same pooled propensity. The correctly specified benchmark uses all $(U,V)$ cells for both nuisances. Each repetition fits all three candidates in two folds, scoring each fold using the other fold’s fit. Fit on counts is exact for the sample group means and binomial totals. Half-count smoothing keeps the fitted propensities interior, and an empty outcome cell falls back to its arm mean or the pooled mean if the arm is empty. [Design table](../validation/refit_parameters.csv) · [Training and scores](../R/refit.R)

The population fits under the two restricted classes are

$$
g_a^{(U)}=bU+a\tau,\qquad g_a^{(V)}=cV+a\tau+2bs(2a-1),\qquad q=1/2.
$$

Given $A=a$, the mean of $U$ is $2s(2a-1)$ and its variance is $1-4s^2$. The factual MSEs are therefore $1+c^2$ for U-only and $1+b^2(1-4s^2)$ for V-only. Choosing $c=b\sqrt{1-4s^2}$ makes them equal. The Brier losses are identical because the propensity model is shared. U-only’s error is $-cV$ in both arms, so its signed bias is proportional to $E[UV]=0$. V-only’s errors are $b[2s(2a-1)-U]$, always opposite in sign to $U$. They align with $q-e=-sU$, give bias $4bs$ and attain the absolute-bias bound for their own cell magnitudes. The perturbation multiplies $c$ by a declared factor to move away from exact risk calibration. [Exact limits](../validation/refit_population.csv) · [Perturbation results](../validation/refit_perturbed.csv)

### First-order variance after refitting

For U-only, let $p_u=P(U=u)$ and $e_u=P(A=1\mid U=u)$. The derivative of $E[\psi]$ with respect to the treated outcome group mean is $p_u(1-e_u/q)$. The influence function of that mean is $A\mathbf 1(U=u)(Y-g_1(u))/(p_u e_u)$. Their product adds to the direct score’s treated residual coefficient $1/q$ and changes it to $1/e_u$. The control derivative is $p_u[(1-e_u)/(1-q)-1]$, so the control coefficient becomes $-1/(1-e_u)$. With equal fold sizes, each half supplies the training contribution for the other half. A pooled propensity derivative contributes zero because the arm residuals are centered. For V-only, $P(A=1\mid V)=q$ makes the outcome derivatives vanish within its fitted groups. Its pooled propensity derivative also vanishes.

The two restricted population scores in the calibrated design have the same naive SD, $2\sqrt{1+c^2}$. The U-only refit instead has first-order SD $2\sqrt{(1+c^2)/(1-4s^2)}$. The V-only refit retains score SD $2\sqrt{1+b^2(1-4s^2)}$ but has nonzero bias. The correctly specified benchmark has first-order SD $2/\sqrt{1-4s^2}$. Thus the limiting standardized drift in V-only is $\sqrt n(4bs)/\sigma_{\mathrm{IF},V}$, while U-only’s problem is an underestimated interval width. Numerical derivatives of atom reweightings verify the influence calculation. The exact first-order widths in the simulation are truth-based diagnostics. [Influence-function tests](../tests/refit.R) · [Exact and empirical dispersion](../validation/refit_population.csv)

For a feasible variance comparison, estimate $e_u$ from the opposite fold with the same half-count smoothing used in the study. Evaluate the held-out AIPW score again with this group propensity only for the score variance. The point estimate remains the average of the original pooled-propensity scores. The revised interval uses the sample SD of the variance-only scores divided by $\sqrt n$. This plug-in follows the first-order calculation for the specified U-only fit and its grouping variable. The simulated truth and oracle widths provide separate comparisons. [Feasible and oracle coverage](../validation/refit_summary.csv) · [Variance under working-model misspecification](https://academic.oup.com/biometrics/article/81/2/ujaf054/8124911)

The propensity-only comparator keeps the same outcome fits and uses the out-of-fold estimate of $e_u$ for both the point estimate and its standard error. On the same **6,000** weak-overlap draws at **4,000** observations, the original score interval covers in **4,241 (70.68%)**, the variance-only interval in **5,696 (94.93%)**, and the group-propensity interval in **5,680 (94.67%)**. The latter two intervals thus use identical widths in each repetition and differ only in their centers. [Paired refit results](../validation/refit_summary.csv)

### Empirical sandwich and full-refit bootstrap

For the U-only group means, the pooled-propensity population score reduces to the g-computation functional $E[g_1(U)-g_0(U)]$ along every regular perturbation of the law. The residual terms have zero expectation in each arm given $U$. The empirical sandwich evaluates the derivative of this functional at the full-sample empirical law. Its influence values are the centered group-propensity scores, using full-sample arm means and unsmoothed $e_u$. This calculation requires that both arms occur in each group. [Derivative check](../tests/bootstrap.R) · [Variance under misspecification](https://arxiv.org/abs/2404.16166)

For the bootstrap, hold the original fold sizes and membership pools fixed. Resample observations with replacement within each fold, refit both the pooled propensity and the U-only outcome regressions, and recompute the cross-fitted estimate. Use the SD of the **399** bootstrap estimates with the usual normal cutoff and the original cross-fitted center. In **1,000** separate weak-overlap replications at $n=4{,}000$, the original score interval covers in **717** draws, the variance-only plug-in in **951**, and the sandwich and bootstrap each in **948**. The bootstrap’s paired gain over the ordinary score interval is **23.1** percentage points (Monte Carlo SE **1.33** points). The comparison keeps the prespecified U-only model fixed and evaluates variance estimation in this finite design. [Paired benchmark](../validation/refit_bootstrap.csv) · [Benchmark code](../analysis/refit_bootstrap.R)

### Sensitivity to the near-tie rule

Each repetition uses a separate validation draw. The two fold-fitted models’ factual MSE and Brier losses are evaluated on that draw separately and averaged with fold-size weights. A near tie means each absolute loss difference is within its declared tolerance. Because U-only and V-only share propensity fits, the Brier tolerance always holds for that pair. The reported tie frequency is a property of this experiment, with a known omitted-feature structure and a fixed validation size. Coverage is reported for all draws and conditional on the near-tie draws, with Monte Carlo differences paired within each subset. [Paired refit results](../validation/refit_summary.csv)

The sensitivity run holds the two estimation folds fixed within each replicate and varies the size of a separate validation draw and the factual MSE tolerance. The smaller holdouts are nested within the larger ones. The shared Brier predictions make the Brier comparison pass for every pair at a nonnegative tolerance. The table reports how often models qualify, the conditional coverage comparison and its paired Monte Carlo error when at least two qualifying pairs are available. Marginal simulated coverage is reported with hit counts and Wilson intervals. As a separate policy, each replicate can choose the candidate with the lower held-out MSE, breaking an exact tie in favor of U-only. Under better overlap at the headline size, this rule covers in **3,667/6,000 (61.12%)** across all draws and **2,216/3,651 (60.70%)** among near ties. [Near-tie sensitivity](../validation/refit_sensitivity.csv) · [Selection results](../validation/refit_summary.csv)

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

## Reporting near-tied validation losses

In the separate weak-overlap reporting example, the first replicate passing the loss rule gives MSE **1.0061** and **1.0085**. The Brier loss is **0.2502** for both. Report the fitted overlap on each scored fold, along with the fold-specific and pooled ATEs. Both models score the same folds and share a pooled propensity fitted on the opposite fold. A one-point fitted range within each fold here reflects that pooling. [Reporting example](../validation/reporting_example.csv)

| Candidate | Fold 1 ATE | Fold 1 fitted $q$ | Fold 2 ATE | Fold 2 fitted $q$ | Pooled ATE (95% Wald interval) |
| --- | ---: | ---: | ---: | ---: | ---: |
| U-only | 1.159 | 0.488 | 0.749 | 0.480 | 0.954 [0.891, 1.016] |
| V-only | 1.212 | 0.488 | 1.070 | 0.480 | 1.141 [1.079, 1.203] |

The examples establish possible mechanisms on finite support. Prevalence under continuous covariates, arbitrary learners, unmeasured confounding or policy data remains outside the design. Real validation scores can flag candidates for a sensitivity comparison, while recovering the signed error requires additional assumptions or known truth. The overlap settings, misspecification and signal calibration are deliberate. [Validation index](../validation/README.md)

## Prior work

Predictive loss and causal accuracy have been compared in settings with refitted learners and partial linear scores. Existing AIPW implementations also accept external nuisance predictions. The distinct study here keeps the factual prediction loss fixed cell by cell in the finite-support experiment, derives the attainable standardized shift for that family, then examines bias and variance under explicitly restricted refits. [Predictive error and causal inference](https://arxiv.org/html/2609.00071v3) · [Causal model-selection benchmark](https://arxiv.org/abs/2302.00370) · [Rate-double-robust falsification](https://arxiv.org/abs/2306.10590) · [AIPW nuisance inputs](https://yqzhong7.github.io/AIPW/reference/AIPW_nuis.html) · [DoubleML coverage examples](https://docs.doubleml.org/doubleml-coverage/irm/irm.html)
