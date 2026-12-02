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

### Simulation and coverage ablation

The fixed experiment uses four equally likely strata, unit Rademacher noise and three shared-arm sign patterns. Symmetric propensities and equal magnitudes give exact cancellation for `++++`, partial cancellation for `+++-`, and full reinforcement for `++--`. The good- and weak-overlap designs share the same cell means. Starting at the smallest sample size, both nuisance errors are scaled by $(250/n)^\alpha$, with $\alpha\in\{0,3/8,1/4,1/8\}$. Their product is fixed, faster than $n^{-1/2}$, of that order, or slower. This is a triangular-array perturbation of known nuisances. It isolates the second-order remainder studied in orthogonal-score estimation. [Fixed settings](../validation/fixed_config.csv) · [Orthogonal scores and cross-fitting](https://arxiv.org/abs/1608.00060)

For each design and sample size, all sign patterns use the same independent multinomial draw of counts on the finite joint support. This has exactly the distribution of scoring each observation individually. Each nominal interval is $\bar\psi\pm z_{.975}s_\psi/\sqrt n$, with $s_\psi$ the sample score SD. If the score mean were normal with exact variance, its coverage would be

$$
C_N(B,\sigma)=\Phi\left(z_{.975}-\frac{\sqrt n B}{\sigma}\right)-\Phi\left(-z_{.975}-\frac{\sqrt n B}{\sigma}\right).
$$

The normal ablation first changes $B$ at the cancelling score SD, then changes the SD at the new bias. This comparison allocates the approximation’s loss in that order. At the headline sample size, these losses are about **94.07** and **0.02** percentage points. Subtracting the exact signed bias on each of the same reinforcing draws, while keeping its original interval width, gives **95.50%** coverage. This second comparison operates on the Monte Carlo draws and uses no normal approximation to the estimator’s sampling distribution. [Normal ablation](../validation/normal_ablation.csv) · [Coverage and interval widths](../validation/fixed_coverage.csv)

Marginal coverage MCSE is $\sqrt{\widehat p(1-\widehat p)/R}$ for $R$ repetitions. Paired coverage MCSE is the sample SD of the within-repetition coverage-indicator differences divided by $\sqrt R$. The archived counts let a reader reproduce both quantities. Wilson Monte Carlo intervals give context for zero-hit rows, where the marginal plug-in MCSE itself is zero. [Paired counts](../validation/fixed_pairs.csv) · [Wilson references](../validation/mc_intervals.csv) · [Simulation reporting framework](https://doi.org/10.1002/sim.8086)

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

Each repetition uses a separate validation draw. The two fold-fitted models’ factual MSE and Brier losses are evaluated on that draw separately and averaged with fold-size weights. A near tie means each absolute loss difference is within its declared tolerance. Because U-only and V-only share propensity fits, the Brier tolerance always holds for that pair. The reported tie frequency is a property of this experiment, with a known omitted-feature structure and a fixed validation size. Coverage is reported for all draws and conditional on the near-tie draws, with Monte Carlo differences paired within each subset. [Paired refit results](../validation/refit_summary.csv)

![Coverage after refitting, conditional on the declared validation-loss tolerances.](../validation/refit.png)

<sub>Coverage as a function of estimation sample size, restricted to near-tied pairs.</sub>

## Reporting near-tied validation losses

In the separate weak-overlap reporting example, the first replicate passing the loss rule gives MSE **1.0061** and **1.0085**, with identical Brier loss. The fitted ATE and ordinary Wald interval are **0.954 [0.891, 1.016]** under U-only and **1.141 [1.079, 1.203]** under V-only. In an observational report, show such candidate-to-candidate changes alongside overlap, the common estimand and the validation protocol. The known effect and exact bias and variance components in this example are available because the experiment generated the data. [Reporting example](../validation/reporting_example.csv)

The two designs establish possible mechanisms. Prevalence under arbitrary learners, unmeasured confounding or policy data remains outside the design. Real validation scores can flag candidates for a sensitivity comparison, while recovering the signed error requires additional assumptions or known truth. The overlap settings, misspecification and signal calibration are deliberate. The code and fixtures form separate checks on implementation and inference. [Validation index](../validation/README.md)

## Prior work

Predictive loss and causal accuracy have been compared in settings with refitted learners and partial linear scores. Existing AIPW implementations also accept external nuisance predictions. The distinct study here keeps the factual prediction loss fixed cell by cell in the finite-support experiment, derives the attainable standardized shift for that family, then examines bias and variance under explicitly restricted refits. [Predictive error and causal inference](https://arxiv.org/html/2609.00071v3) · [Causal model-selection benchmark](https://arxiv.org/abs/2302.00370) · [Rate-double-robust falsification](https://arxiv.org/abs/2306.10590) · [AIPW nuisance inputs](https://yqzhong7.github.io/AIPW/reference/AIPW_nuis.html) · [DoubleML coverage examples](https://docs.doubleml.org/doubleml-coverage/irm/irm.html)
