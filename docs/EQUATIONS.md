# Model equations

This file sets out the equations that the critical minerals, chips and AI modules add to GTAP-RD, and where each one sits in the code. The base model, its production and trade nests and its recursive dynamics are those of GTAP v7 (Corong, Hertel, McDougall, Tsigas and van der Mensbrugghe, 2017) and GTAP-RD (Aguiar, Corong and van der Mensbrugghe, 2019b), as implemented in Julia by Ivanič (2025). They are not repeated here.

Notation: $i$ goods, $a$ activities, $r, s$ regions, $t$ years, $o$ occupations, $k$ critical goods, $g$ chip goods. A bar marks a ceiling or cap, a superscript $ref$ the run's comparison path. Codes used in the code and below: `ica` advanced logic, `icl` mature logic, `icm` memory, `icmb` China's memory back end, `tol` chipmaking tools, `ree` rare earths, `mag` magnets, `yt` yttrium, `ga` gallium, `ge` germanium, `sb` antimony, `w` tungsten.

The environment switch that sets each parameter is given in `CODE` font. [PARAMETERS.md](PARAMETERS.md) gives the values and their sources.

## Where the code is

| File | What it holds |
|---|---|
| `GTAP-modules/rare_earth_nest.jl` | `RareEarthNest`: the critical-goods nest, fixed content, thrift, caps and their premiums, supply outside China, the chip capacity ceiling, the capital floor, tools and learning. Equations 1, 4 to 11. |
| `GTAP-modules/ai_tasks.jl` | `AiTasks`: the AI task layer, the cost of an AI task, the chip stock and its financing. Equations 2 and 3. |
| `GTAP-modules/tools_invest.jl` | `ToolsInvest`: chipmaking tools in investment. Equation 6h. |
| `GTAP-modules/rare_earths_data.jl` | `ree_split`: splits the critical goods and chips out of their parent sectors in the base data. |
| `GTAP-modules/gtap_e.jl` | GTAP-E capital-energy nest (Burniaux and Truong, 2002). |
| `GTAP-RD-revised/GTAPRD.jl` | Recursive dynamics: capital accumulation, investment, the yearly loop. |
| `scenarios/ai_ci_link/run_link.jl` | Reads the run settings from the environment, builds the modules and runs the baseline and the scenario year by year. |

## 1. Trade nests and the critical-goods nest

Each intermediate good is an Armington composite of home and imported goods, with elasticity $\sigma_D$, and imports are a CES of sources with elasticity $\sigma_M$ (standard GTAP). For the split minerals both take the values of the parent sector; for advanced logic both are 9.1 (`CHIP_HOME_SIGMA`, `REE_SIGM_GOODS`). The home-against-imported elasticity is recalibrated at the base in `run_link.jl` (`home_sigma_cells`, `POST_CAL!`).

**Labour market.** Employment in each region and year is fixed at its SSP2 path and the wage clears the market (`SPEC=rde`):

$$\sum_a L_{a,r,t} = \bar L_{r,t}.$$

**Critical-goods nest (CRESH).** Buyers other than the fixed-content makers combine each critical good $k$ with their other intermediates $x_{oth}$ in a CRESH nest (Hanoch, 1971) whose output is the intermediate composite $Q^{int}$. With $\tilde p_k$ the price of $k$ relative to its base-year price, $\tilde P$ the nest's price index relative to its base value, $S_k$ base cost shares and $L$ the nest's shadow index (zero at the base):

$$\log\frac{x_k}{\bar x_k} - \log\frac{Q^{int}}{\bar Q^{int}} = \varepsilon_{k,t}\,(L - \log \tilde p_k) \qquad (1a)$$

$$\sum_k S_k\,\frac{\varepsilon_{k,t}}{\varepsilon_{k,t}-1}\Big(e^{(\varepsilon_{k,t}-1)(L-\log\tilde p_k)} - 1\Big) = 0 \qquad (1b)$$

$$\tilde P = \sum_k S_k\,\tilde p_k\,e^{\varepsilon_{k,t}(L-\log\tilde p_k)} \qquad (1c)$$

The sums run over the critical goods and $x_{oth}$. When all $\varepsilon_k$ are equal the nest is CES. Where $|\varepsilon_k - 1| < 10^{-4}$ the term $(e^{(\varepsilon-1)z}-1)/(\varepsilon-1)$ is replaced by its second-order expansion.

Code: `rare_earth_nest.jl`, `extend_model!` (nest set-up) and `_re_price`; elasticities by year from `re_eps`, `re_epsg` (9).

## 2. The AI task channel

AI's share of the tasks of occupation $o$ in activity $a$ follows its cost:

$$\Gamma_{o,a,r,t} = \Gamma^{max}_{o,a,r,t}\,\frac{F(\rho_{o,a,r,t})}{F(\rho_c)}, \qquad F(\rho) = \frac{1}{1+\rho^{\theta}}, \qquad \rho = \frac{p_K A^{L}}{w} \qquad (2a)$$

with $\theta$ = `AI_THETA`, $w$ the occupation's wage including taxes on labour, and $\rho_c$ solving $\rho_c\,S(F(\rho_c)) = 1 - c$, where $S(q)$ is the mean cost ratio of the cheapest share $q$ of tasks and $c = 0.27$ the average saving on the tasks AI takes (Acemoglu, 2025). $\Gamma^{max}$ comes from the task data in `inputs/derived/model_tasks_link_sector.csv.gz`, built outside the model.

The occupation's input is a CES of AI and human tasks with elasticity $\sigma$ = `AI_SIGMA`:

$$\big(p^{fe}\big)^{1-\sigma} = \Gamma\,(S_\sigma\,p_K)^{1-\sigma} + (1-\Gamma)\Big(\frac{w}{A^{L}}\Big)^{1-\sigma}, \qquad X = q^{fe}\,\Gamma\,S_\sigma\Big(\frac{p^{fe}}{S_\sigma\,p_K}\Big)^{\sigma} \qquad (2b)$$

with $S_\sigma$ the power mean of order $1-\sigma$ of the cost ratios of the tasks AI takes and $X$ the AI tasks. The augmentation of the human tasks left follows adoption (`AUG_ENDOGENOUS=1`):

$$A^{L} = 1 + (A^{L,max}-1)\,\frac{\Gamma}{\Gamma^{max}} \qquad (2c)$$

The unit cost of an AI task is

$$p_{K} = \frac{1}{A_K}\Big[p_{cap}\,k_c + p_{ely}\,e_c + \phi \sum_{g \in \{ica,\,icm\}} p_{g}\,\frac{h_g}{E_{r,t}} + \sum_{e} p_{e}\,h_e\Big]$$

with electricity share `ELY_SHARE`, chip share `AI_CHIP_SHARE`, makers' share of a chip's price `AI_CHIP_FAB`, memory share `AI_CHIP_MEM`, and $E_{r,t}$ the efficiency per chip (one except in the efficiency test, `CHIP_EFF`).

**Chips as a stock.** With life $L$ = `AI_CHIP_LIFE` and $\delta = 1/L$:

$$I_{g,r,t} = c_{g,r,t}\,\frac{X_{r,t}/E_{r,t} - (1-\delta)X_{r,t-1}/E_{r,t-1}}{\delta}, \qquad \min\big(X_{r,t} - (1-\delta)X_{r,t-1},\; 1 - \phi_{r,t}\big) = 0 \qquad (2d)$$

When the condition binds, purchases are zero and the rental rate $\phi$ on installed chips falls below one. Other data-centre equipment $e$ rides on the same stock with its own wear rate $\delta_e$, purchases $c_e\max(0, X_t - (1-\delta_e)X_{t-1})/\delta_e$. The starting stock in 2025 is inherited from growth over 2023 to 2025 at `AI_CHIP_INHERIT`.

Code: `ai_tasks.jl`, `AiTasks` constructor (options) and `extend_model!` (`ai_capital`, `ai_power`, `hw_x`, `hw_new`, `hw_new_g`, `hw_new_e`).

## 3. Financing AI hardware from saving

With $H^{hw}_{r,t-1}$ last year's installed hardware stock and $N_{r,t}$ this year's purchases, income is charged only the wear (`AI_HW_FINANCE=saving`):

$$Y_{r,t} = \text{factor income} + \text{taxes} + R^{hw}_{r,t} - \delta\,H^{hw}_{r,t-1} \qquad (3a)$$

and the net purchases $N_{r,t} - \delta H^{hw}_{r,t-1}$ are investment, so that

$$\sum_r p^{s}_{r,t}\,q^{s}_{r,t} = \sum_r p^{cgds}_{r,t}\,I^{ord}_{r,t} + \sum_r \big(N_{r,t} - \delta\,H^{hw}_{r,t-1}\big). \qquad (3b)$$

With `AI_HW_FINANCE=income` the whole purchase is taken out of income instead.

The GDP measure reported adds AI hardware purchases, at first-year prices, to the model's real GDP at constant first-year prices:

$$\text{gdp\_ai\_fy}_{r,t} = \text{gdp\_fy}_{r,t} + N^{chips}_{r,t} + N^{equip}_{r,t} \qquad (3c)$$

Code: `ai_tasks.jl`, `hw_charge`, `_at_income_constraint`; the GDP measure is built in `scenarios/ai_ci_link/extract_link.jl`.

## 4. Chipmaking capacity, China's build-out and learning

**Fixed content** for chip plants, toolmakers and magnet makers (the `content` buyers):

$$q_{k,a,r,t} = \alpha_{k,a,r}\,q_{a,r,t} \qquad (4)$$

**Yttrium thrift** for every buyer (`LINK_THRIFT_ETA`), with $\eta_t = \max(0, \eta - \varepsilon_{yt,t})$ for buyers in the CRESH nest and $\eta$ for fixed-content buyers:

$$\frac{q_{yt,a,r,t}}{q_{a,r,t}} \propto \left(\frac{p_{yt,r,t}/P_{a,r,t}}{p^{ref}_{yt,r,t}/P^{ref}_{a,r,t}}\right)^{-\eta_t} \qquad (5)$$

Code: `rare_earth_nest.jl`, `thrift_eta` in `extend_model!` and `before_solve!`.

**Growth ceiling and capacity premium** (`CHIP_CAP=pace`, `CHIP_PACE`):

$$q_{g,r,t} \le \bar Q_{g,r,t} = (1+\gamma_g)\,T_{g,r,t} - L_{g,r,t}, \qquad \lambda^o_{g,r,t} \ge 1 \;\perp\; \bar Q_{g,r,t} - q_{g,r,t} \ge 0 \qquad (6a)$$

$T$ is the larger of past peak output, the 2025 capacity base, the baseline's output of the year before and last year's ceiling. The premium $\lambda^o$ sits on the makers' output tax; its revenue is shared between the designers' region and the makers' owners (`CHIP_PREMIUM_TO`, `CHIP_PREMIUM_OWN`). A one-year step in the ceiling is read from `CHIP_PACE_PATH`.

**Capacity lost to the tool controls** (`CHIP_TOOLS_CUT`, `CHIP_TOOLS_S`, `CHIP_TOOLS_LINK`):

$$L_{g,r,t} = (1-d)\,L_{g,r,t-1} + (1-f_{g,t})\max\big(0,\ \bar Q^{ref}_{g,r,t} - (1-d)\bar Q^{ref}_{g,r,t-1}\big), \qquad f_{g,t} = s_g + (1-s_g)(1-\text{cut}) \qquad (6b)$$

With `CHIP_TOOLS_RECV=1`, $f_{g,t}$ is the smaller of this and the region's tools received relative to the reference, so that a shortfall of tools caused by a mineral cut to toolmakers also limits chip capacity.

**Capital floor** (`CHIP_CAPFLOOR`). With $H$ the capital the makers hold (used plus idle, $I^{idle}$), $\lambda^k$ the ratio of the makers' capital rental to the region's and $\lambda_{min} = 10^{-6}$:

$$H_{g,r,t} \ge (1-\delta_s)\,H_{g,r,t-1} \;\perp\; \lambda^{k}_{g,r,t} \le 1, \qquad I^{idle}_{g,r,t} \ge 0 \;\perp\; \lambda^{k}_{g,r,t} \ge \lambda_{min} \qquad (6c)$$

Code: `rare_earth_nest.jl`, `extend_model!` (variables `re_olam`, `re_ocap` for the ceiling; `re_kflam`, `re_kfloor`, `re_kidle` for the floor) and `before_solve!` (the yearly ceiling and the tools rule, `pace_tools_cut`, `pace_tools_recv`).

**China's catch-up in mature logic and memory** (`CHIP_CATCHUP`): output productivity is the baseline's times

$$A^{cu}_{a,t} = \bar A_a^{\,\min(t-2022,\,3)/3} \qquad (6d)$$

with the yearly values in `inputs/scenarios/supply/china_chip_catchup.csv`.

**China's projected capacity path and learning** (`CHIP_PACE_FLOOR`, `CHIP_HOME_LEARN_ENDO=chn:ica:b:start:s`):

$$\bar Q_{ica,chn,t} = \max\big(\bar Q^{(6a)}_{ica,chn,t},\; A_t^{\,s}\,F_t\big) \qquad (6e)$$

$$A_t = \max\Big\{1,\ \Big(\frac{Z + \sum_{\tau=2027}^{t-1} q_{ica,chn,\tau}}{Z + \sum_{\tau=2027}^{t-1} q^{ref}_{ica,chn,\tau}}\Big)^{b}\Big\} \qquad (6f)$$

$F_t$ is the path in `inputs/scenarios/references/china_buildout/pacefloor.csv`; $q^{ref}$ and $Z$ come from the reference file given by `CHIP_TOOLS_REF`. $A_t$ also scales the output productivity of China's advanced-logic industry. Code: `rare_earth_nest.jl`, `_re_learn_endo_A` and `before_solve!`.

**Memory capacity moved to Korea under a tool cut** (`CHIP_TOOLS_MOVE=icm:chn:kor:ω`):

$$\bar Q_{icm,chn,t} \leftarrow \bar Q_{icm,chn,t} - \omega\,\Delta_{t}, \qquad \bar Q_{icm,kor,t} \leftarrow \bar Q_{icm,kor,t} + \omega\,\Delta_{t} \qquad (6g)$$

with $\Delta_t$ China's memory capacity additions in year $t$. Code: `pace_move` in `before_solve!`.

**Tools in investment** (`CHIP_TOOLS_INV_SIGMA`, module `ToolsInvest`). Tools leave the fixed investment bundle for a nest with elasticity $\sigma_T$ against the rest of investment:

$$q^{I}_{T,r,t} = Q^{I}_{r,t}\,a_{T,r}\Big(\frac{\rho_{T,r,t}}{P^{I}_{r,t}}\Big)^{-\sigma_T}, \qquad (P^{I}_{r,t})^{1-\sigma_T} = \theta_{r,t}\,\rho_{T,r,t}^{\,1-\sigma_T} + (1-\theta_{r,t})\,\rho_{R,r,t}^{\,1-\sigma_T} \qquad (6h)$$

with prices relative to the reference run's same year and $\theta$ the tools' share of investment there. Code: `tools_invest.jl`.

**China's memory back end** (`CHIP_ICMB=1`, `CHIP_ICMB_SIGMA`): China's memory is made by its own fabs and by back-end plants that package imported dies; the two combine with elasticity `CHIP_ICMB_SIGMA`. Code: `scenarios/ai_ci_link/icmb_split.jl` and `run_link.jl`.

## 5. Caps, premiums, supply outside China and the per-mineral clock

**Cap blocks** (`LINK_CAPS`). A block limits flows of good $g$ from sources $S$ to destinations $D$, with a price wedge $\lambda$:

$$\sum_{s\in S}\sum_{d\in D} q^{xs}_{g,s,d,t} \le \bar M_{k,t}, \qquad \lambda_{k,t} \ge 1 \;\perp\; \bar M_{k,t} - \sum_{s\in S}\sum_{d\in D} q^{xs}_{g,s,d,t} \ge 0 \qquad (7)$$

With $a = \log\lambda$ and $b = \log\bar M - \log\sum q^{xs}$, the pair is solved in the smoothed Fischer-Burmeister form $a + b - \sqrt{a^2+b^2+\mu^2} = 0$ (Fischer, 1992). `RE_FB_NONCANCEL=1` writes it in the algebraically equal form $(2ab - \mu^2)/(a + b + \sqrt{a^2+b^2+\mu^2}) = 0$, which avoids cancellation when $a + b$ is large. The cap follows the cut path in `LINK_CAP_PATH`, phased in over `REE_PHASE` years from `LINK_START` (`re_phase`, `re_block_cut`). Who receives the premium:

- `LINK_RENT_EXPORTER`: $\lambda$ multiplies the export tax; the revenue $(\lambda-1)pq$ is paid to the selling regions in proportion to their share of the capped imports. Transfers sum to zero.
- `LINK_RENT_IMPORTER`: $\lambda$ multiplies the import tax, and the importer keeps it.
- `REE_RENT_WASTE`: the premium is a Hicks-neutral productivity loss instead of a transfer.

**Stocks** (`LINK_STOCKS_CARRY`, in years of normal flow). With $c_t$ the cut in year $t$:

$$b_{g,d,t} = \max\big(0,\ c_t - S_{g,d,t}\big), \qquad S_{g,d,t+1} = S_{g,d,t} - (c_t - b_{g,d,t}) \qquad (7a)$$

and the cap uses $b$ in place of $c$. Code: `run_link.jl`, `link_stocks_carry`.

**Buyer caps** (a block with a buyer list, e.g. `xica:ica:US_BLOC:CN_BLOC:0.001:ict`). The cap limits the named buyers' total imports of $g$ into $D$, with $\lambda$ on those buyers' import tax:

$$\sum_{d\in D}\sum_{a\in B} q^{fm}_{g,a,d,t} \le \sum_{d}\sum_{a\in B} q^{fm,ref}_{g,a,d,t} - c\sum_{d}\frac{\sum_{s\in S} q^{xs,ref}_{g,s,d,t}}{\sum_{s'} q^{xs,ref}_{g,s',d,t}}\sum_{a\in B} q^{fm,ref}_{g,a,d,t} \qquad (7b)$$

The reference purchases come from `LINK_CAP_REF`. Code: `_re_buyer_parts` and `extend_model!`.

**Rerouting block** (`LINK_REROUTE=NONBLOC`, `LINK_REROUTE_GROW`). While China's cut on mineral $g$ to $D$ bites, third countries' sales of $g$ to $D$ are capped at their reference level, with the wedge on the sellers' export tax:

$$\sum_{s\in R}\sum_{d\in D} q^{xs}_{g,s,d,t} \le (1-0.001)\,m_{t}\sum_{s\in R}\sum_{d\in D} q^{xs,ref}_{g,s,d,t} \qquad (7c)$$

with $m_t = 1$, except for the regions named in `LINK_REROUTE_GROW`, whose sales may grow with their own capacity path. Code: `run_link.jl`, `link_reroute`.

**Supply outside China** (`REE_CAP_PATH`, `REE_CAP_PATH_REG`, `REE_CAP_PATH_REAL`, `REE_CAP_PATH_K_GOODS`, `REE_CAP_PATH_K2_GOODS`, `REE_CURVE_FROM`, `REE_CAP_PATH_HARD`). For mineral $k$ and region $r \ne$ China:

$$q_{k,r,t} \le C_{k,r,t}\,\big(\lambda^{h}_{k,r,t}\big)^{\zeta_{k,t}} \;\perp\; \lambda^h_{k,r,t} \ge 1, \qquad C_{k,r,t} = \max\big(I_{k,r}(t)\,q^{B}_{k,r,2025},\ q^{B}_{k,r,t}\big) \qquad (8)$$

with $q^B$ baseline output, $I_{k,r}(t)$ the build-out path index, and $\zeta_{k,t}$ the short-run supply elasticity before the mineral's curve year and the long-run value from it. The premium $\lambda^h$ sits on the makers' output tax. From the curve year the makers' natural-resource input also follows GTAP-RD's capacity curve,

$$\log q^{esf} - \log c_q - c_k\big(\log(p^{es}/p^{priv}) - c_l\big) = 0,$$

where $q^{esf}$ is the natural-resource capacity offered, $q^{es}$ the amount used, $p^{es}$ its rental price, $p^{priv}$ the price of private consumption, $p^{factwld}$ the world factor price, and $c_q$, $c_k$, $c_l$ the curve's level, slope and shift, calibrated to the base (GTAP-RD's capacity curve; Aguiar, Corong and van der Mensbrugghe, 2019b). Idle capacity is cleared by the complementarity $a = \log q^{esf} - \log q^{es}$, $b = \log(p^{es}/p^{factwld}) - \log(r^{idle}\,\bar p^{es}/\bar p^{fw})$ in the same smoothed form (`REE_IDLE`). Code: `re_out_path`, `re_path_index`, variables `re_hlam`, `re_hcap`, `re_hk`, `re_cq`, `re_ck`, `re_cl`.

**The per-mineral "use less" clock** (`REE_EPS_GOODS=g:short:long[:start]`, `REE_EPS_SHAPE=geometric`). With $t_{0,k}$ the start year of mineral $k$:

$$\varepsilon_{k,t} = \begin{cases} \varepsilon^{S}_k, & t \le t_{0,k} \\ \varepsilon^{L}_k - (\varepsilon^{L}_k - \varepsilon^{S}_k)\,\psi_k^{\,t - t_{0,k}}, & t > t_{0,k} \end{cases} \qquad \psi_k = 1 - \frac{\varepsilon^S_k}{\varepsilon^L_k} \qquad (9)$$

Other inputs and goods without their own value follow a straight line from `REE_EPS` in the start year to `REE_EPS_LONG` in `REE_EPS_YEAR` (`REE_EPS_SHAPE=linear`, `_re_line`). The sourcing elasticity $\sigma_M$ follows the same straight-line form from its base value to `REE_SIGM_LONG` in `REE_SIGM_YEAR`. Code: `re_eps`, `re_epsg`, `re_sigm`.

**Targeted refusal to chip plants** (`LINK_CAPS` blocks on named buyers with `LINK_CAP_PATH` from `inputs/scenarios/cuts/targeted_*.csv`). For refused mineral $g$, allied region $r$, refusal share $R$, China's import share $\chi_{g,r}$, leakage $\lambda^L$, new supply outside China $\Delta X_{g,t}$, the plants' purchases from China $P_g$, the share $\iota$ of new supply reaching plants, and the saving per chip $c_g$:

$$s_{g,r} = R\,\chi_{g,r}\,(1-\lambda^{L}), \qquad N_{g,t} = \min\!\left(1, \frac{\iota\,\Delta X_{g,t}}{R\,P_g\,(1-\lambda^{L})}\right), \qquad A_{g,r,t} = 1 - s_{g,r}\,(1 - N_{g,t}) \qquad (10)$$

$$\frac{Q_{r,t}}{Q^{ref}_{r,t}} \le \min_{g} \min\!\left(1, \frac{A_{g,r,t}}{1 - c_g}\right) \qquad (11)$$

In the code (11) is imposed as a cap, in the form of (7), on the chip plants' and toolmakers' imports of $g$; the cut files hold the yearly values of $A_{g,r,t}/(1-c_g)$. With `LINK_CAP_ON_OUTPUT` the wedge on the chip plants sits on their output tax, weighted by their mineral intensity.

## Solution method

Each year is solved as a square system with Ipopt (Wächter and Biegler, 2006) through JuMP (Lubin et al., 2023), starting from the previous year's solution, with a zero Hessian of the Lagrangian (`ZERO_HESS=1`, `GTAP-RD-revised/zero_hessian.jl`): the system has a zero objective, so the Newton step does not use it. Every complementarity condition is in the smoothed Fischer-Burmeister form with $\mu = 10^{-5}$ ($10^{-4}$ for 2d). Each year's shock is applied in steps (`DYN_STEPS`, `DYN_HARD_YEARS`), with step sizes that shrink near the end of the year (`STEP_POWER`) and $\mu$ tightened across the steps (`MU_STEP_TIGHTEN`). These change the path to the solution, not the solution. `LANE_CLOSE=mag,w:1e-12` fixes a magnet or tungsten trade lane whose flow falls below $10^{-12}$ of the importer's total imports of that good, and drops its share equation, so the system stays square.

A run counts as solved only if every year to `LAST_YEAR` solves, every saved state passes `tools/check_state.jl` (which re-evaluates the market-clearing equations of every good and the labour and human-task equations of the AI layer from the saved values, to a relative tolerance of 1e-6), and, with every restriction switched on but set to zero, the run reproduces its comparison path within `LINK_NOSHOCK_TOL`.

## References

- Aguiar, A., Corong, E. and van der Mensbrugghe, D. (2019b). The GTAP Recursive Dynamic (GTAP-RD) Model: Version 1.0. GTAP.
- Burniaux, J.-M. and Truong, T. P. (2002). GTAP-E: An Energy-Environmental Version of the GTAP Model. GTAP Technical Paper 16.
- Corong, E., Hertel, T., McDougall, R., Tsigas, M. and van der Mensbrugghe, D. (2017). The Standard GTAP Model, Version 7. Journal of Global Economic Analysis 2(1).
- Fischer, A. (1992). A special Newton-type optimization method. Optimization 24.
- Hanoch, G. (1971). CRESH production functions. Econometrica 39(5).
- Ivanič, M. (2025). The GTAP v7 model in Julia. Journal of Global Economic Analysis 10(1). Code: <https://github.com/mivanic/GlobalTradeAnalysisProjectModelV7.jl>
- Lubin, M. et al. (2023). JuMP 1.0. Mathematical Programming Computation 15.
- Wächter, A. and Biegler, L. T. (2006). On the implementation of an interior-point filter line-search algorithm. Mathematical Programming 106.
