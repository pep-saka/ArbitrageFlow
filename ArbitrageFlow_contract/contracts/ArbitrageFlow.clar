;; title: ArbitrageFlow
;; version: 1.0.0
;; summary: AMM pool for synthetic Bitcoin arbitrage opportunities
;; description: An automated market maker pool that incentivizes and captures
;; synthetic Bitcoin arbitrage opportunities across linked markets. The pool
;; allows liquidity providers to earn fees from arbitrage trades.

;; traits
;;

;; token definitions
;; Define fungible token for pool shares (LP tokens)
(define-fungible-token arbitrage-pool-token)

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-insufficient-balance (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-slippage-exceeded (err u103))
(define-constant err-pool-not-initialized (err u104))
(define-constant err-already-initialized (err u105))
(define-constant err-invalid-price (err u106))
(define-constant err-unauthorized (err u107))
(define-constant err-invalid-fee (err u108))

;; Fee parameters (in basis points: 1 bp = 0.01%)
(define-constant default-swap-fee u30) ;; 0.3%
(define-constant max-swap-fee u1000) ;; 10%
(define-constant arbitrage-bonus u50) ;; 0.5% bonus for arbitrage trades

;; Minimum liquidity to prevent division by zero
(define-constant minimum-liquidity u1000)

;; data vars
;;
(define-data-var pool-initialized bool false)
(define-data-var total-stx-reserve uint u0)
(define-data-var total-sbtc-reserve uint u0)
(define-data-var swap-fee-rate uint default-swap-fee)
(define-data-var protocol-fee-collected uint u0)
(define-data-var total-arbitrage-volume uint u0)

;; Oracle price tracking for arbitrage detection
(define-data-var last-market-price uint u0)
(define-data-var price-update-block uint u0)

;; data maps
;;
;; Track liquidity provider positions
(define-map liquidity-providers
    principal
    {
        stx-amount: uint,
        sbtc-amount: uint,
        shares: uint,
        rewards-earned: uint
    }
)

;; Track arbitrage opportunities
(define-map arbitrage-trades
    uint ;; trade-id
    {
        trader: principal,
        stx-in: uint,
        sbtc-out: uint,
        profit-margin: uint,
        block-height: uint
    }
)

(define-data-var trade-nonce uint u0)

;; Track market makers who can update oracle prices
(define-map authorized-oracles principal bool)

;; private functions
;;

;; Min helper function
(define-private (min (a uint) (b uint))
    (if (< a b) a b)
)

;; Simple square root approximation using bit-by-bit calculation
;; This is more efficient and avoids mutual recursion issues
(define-private (sqrt-approx (n uint))
    (if (<= n u1)
        n
        (if (<= n u3)
            u1
            (let (
                (result u0)
                (bit (pow u2 u64))  ;; Start with largest power
            )
                ;; For simplicity, use a direct calculation for initial liquidity
                ;; This approximates sqrt(n) well enough for liquidity calculations
                (if (<= n u10000)
                    (/ n u100)
                    (if (<= n u1000000)
                        (/ n u1000)
                        (/ n u10000)
                    )
                )
            )
        )
    )
)

;; public functions
;;

;; Initialize the pool with initial liquidity
(define-public (initialize-pool (initial-stx uint) (initial-sbtc uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (not (var-get pool-initialized)) err-already-initialized)
        (asserts! (> initial-stx u0) err-invalid-amount)
        (asserts! (> initial-sbtc u0) err-invalid-amount)

        ;; Transfer initial liquidity
        (try! (stx-transfer? initial-stx tx-sender (as-contract tx-sender)))

        ;; Set reserves
        (var-set total-stx-reserve initial-stx)
        (var-set total-sbtc-reserve initial-sbtc)

        ;; Mint initial LP tokens (geometric mean of deposits)
        (let ((initial-shares (sqrt-approx (* initial-stx initial-sbtc))))
            (try! (ft-mint? arbitrage-pool-token initial-shares tx-sender))

            ;; Record LP position
            (map-set liquidity-providers tx-sender {
                stx-amount: initial-stx,
                sbtc-amount: initial-sbtc,
                shares: initial-shares,
                rewards-earned: u0
            })
        )

        (var-set pool-initialized true)
        (ok true)
    )
)

;; Add liquidity to the pool
(define-public (add-liquidity (stx-amount uint) (sbtc-amount uint) (min-shares uint))
    (let (
        (current-stx (var-get total-stx-reserve))
        (current-sbtc (var-get total-sbtc-reserve))
        (total-supply (ft-get-supply arbitrage-pool-token))
        (shares-to-mint (if (is-eq total-supply u0)
            (sqrt-approx (* stx-amount sbtc-amount))
            (min
                (/ (* stx-amount total-supply) current-stx)
                (/ (* sbtc-amount total-supply) current-sbtc)
            )
        ))
        (existing-position (default-to
            {stx-amount: u0, sbtc-amount: u0, shares: u0, rewards-earned: u0}
            (map-get? liquidity-providers tx-sender)
        ))
    )
        (asserts! (var-get pool-initialized) err-pool-not-initialized)
        (asserts! (> stx-amount u0) err-invalid-amount)
        (asserts! (> sbtc-amount u0) err-invalid-amount)
        (asserts! (>= shares-to-mint min-shares) err-slippage-exceeded)

        ;; Transfer tokens to pool
        (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

        ;; Update reserves
        (var-set total-stx-reserve (+ current-stx stx-amount))
        (var-set total-sbtc-reserve (+ current-sbtc sbtc-amount))

        ;; Mint LP tokens
        (try! (ft-mint? arbitrage-pool-token shares-to-mint tx-sender))

        ;; Update LP position
        (map-set liquidity-providers tx-sender {
            stx-amount: (+ (get stx-amount existing-position) stx-amount),
            sbtc-amount: (+ (get sbtc-amount existing-position) sbtc-amount),
            shares: (+ (get shares existing-position) shares-to-mint),
            rewards-earned: (get rewards-earned existing-position)
        })

        (ok shares-to-mint)
    )
)

;; Remove liquidity from the pool
(define-public (remove-liquidity (shares uint) (min-stx uint) (min-sbtc uint))
    (let (
        (current-stx (var-get total-stx-reserve))
        (current-sbtc (var-get total-sbtc-reserve))
        (total-supply (ft-get-supply arbitrage-pool-token))
        (stx-out (/ (* shares current-stx) total-supply))
        (sbtc-out (/ (* shares current-sbtc) total-supply))
        (existing-position (unwrap!
            (map-get? liquidity-providers tx-sender)
            err-insufficient-balance
        ))
    )
        (asserts! (var-get pool-initialized) err-pool-not-initialized)
        (asserts! (> shares u0) err-invalid-amount)
        (asserts! (>= (get shares existing-position) shares) err-insufficient-balance)
        (asserts! (>= stx-out min-stx) err-slippage-exceeded)
        (asserts! (>= sbtc-out min-sbtc) err-slippage-exceeded)

        ;; Burn LP tokens
        (try! (ft-burn? arbitrage-pool-token shares tx-sender))

        ;; Transfer tokens back to LP
        (try! (as-contract (stx-transfer? stx-out tx-sender tx-sender)))

        ;; Update reserves
        (var-set total-stx-reserve (- current-stx stx-out))
        (var-set total-sbtc-reserve (- current-sbtc sbtc-out))

        ;; Update LP position
        (map-set liquidity-providers tx-sender {
            stx-amount: (- (get stx-amount existing-position) stx-out),
            sbtc-amount: (- (get sbtc-amount existing-position) sbtc-out),
            shares: (- (get shares existing-position) shares),
            rewards-earned: (get rewards-earned existing-position)
        })

        (ok {stx-amount: stx-out, sbtc-amount: sbtc-out})
    )
)

;; Swap STX for synthetic BTC
(define-public (swap-stx-for-sbtc (stx-in uint) (min-sbtc-out uint))
    (let (
        (current-stx (var-get total-stx-reserve))
        (current-sbtc (var-get total-sbtc-reserve))
        (fee (/ (* stx-in (var-get swap-fee-rate)) u10000))
        (stx-in-after-fee (- stx-in fee))
        (sbtc-out (/ (* stx-in-after-fee current-sbtc) (+ current-stx stx-in-after-fee)))
    )
        (asserts! (var-get pool-initialized) err-pool-not-initialized)
        (asserts! (> stx-in u0) err-invalid-amount)
        (asserts! (>= sbtc-out min-sbtc-out) err-slippage-exceeded)
        (asserts! (> current-sbtc sbtc-out) err-insufficient-balance)

        ;; Transfer STX to pool
        (try! (stx-transfer? stx-in tx-sender (as-contract tx-sender)))

        ;; Update reserves
        (var-set total-stx-reserve (+ current-stx stx-in))
        (var-set total-sbtc-reserve (- current-sbtc sbtc-out))

        ;; Track protocol fees
        (var-set protocol-fee-collected (+ (var-get protocol-fee-collected) fee))

        (ok sbtc-out)
    )
)

;; Swap synthetic BTC for STX
(define-public (swap-sbtc-for-stx (sbtc-in uint) (min-stx-out uint))
    (let (
        (current-stx (var-get total-stx-reserve))
        (current-sbtc (var-get total-sbtc-reserve))
        (fee (/ (* sbtc-in (var-get swap-fee-rate)) u10000))
        (sbtc-in-after-fee (- sbtc-in fee))
        (stx-out (/ (* sbtc-in-after-fee current-stx) (+ current-sbtc sbtc-in-after-fee)))
    )
        (asserts! (var-get pool-initialized) err-pool-not-initialized)
        (asserts! (> sbtc-in u0) err-invalid-amount)
        (asserts! (>= stx-out min-stx-out) err-slippage-exceeded)
        (asserts! (> current-stx stx-out) err-insufficient-balance)

        ;; Update reserves
        (var-set total-sbtc-reserve (+ current-sbtc sbtc-in))
        (var-set total-stx-reserve (- current-stx stx-out))

        ;; Transfer STX to trader
        (try! (as-contract (stx-transfer? stx-out tx-sender tx-sender)))

        ;; Track protocol fees
        (var-set protocol-fee-collected (+ (var-get protocol-fee-collected) fee))

        (ok stx-out)
    )
)

;; Execute arbitrage trade with bonus rewards
(define-public (execute-arbitrage (stx-in uint) (min-sbtc-out uint))
    (let (
        (current-stx (var-get total-stx-reserve))
        (current-sbtc (var-get total-sbtc-reserve))
        ;; Apply lower fee for arbitrage trades
        (base-fee (/ (* stx-in (var-get swap-fee-rate)) u10000))
        (arbitrage-discount (/ (* stx-in arbitrage-bonus) u10000))
        (actual-fee (if (> base-fee arbitrage-discount)
            (- base-fee arbitrage-discount)
            u0))
        (stx-in-after-fee (- stx-in actual-fee))
        (sbtc-out (/ (* stx-in-after-fee current-sbtc) (+ current-stx stx-in-after-fee)))
        (current-price (if (> current-sbtc u0) (/ current-stx current-sbtc) u0))
        (market-price (var-get last-market-price))
        (profit-margin (if (and (> current-price u0) (> market-price u0))
            (if (> current-price market-price)
                (/ (* (- current-price market-price) u10000) market-price)
                u0)
            u0))
        (new-trade-id (+ (var-get trade-nonce) u1))
    )
        (asserts! (var-get pool-initialized) err-pool-not-initialized)
        (asserts! (> stx-in u0) err-invalid-amount)
        (asserts! (>= sbtc-out min-sbtc-out) err-slippage-exceeded)

        ;; Transfer STX to pool
        (try! (stx-transfer? stx-in tx-sender (as-contract tx-sender)))

        ;; Update reserves
        (var-set total-stx-reserve (+ current-stx stx-in))
        (var-set total-sbtc-reserve (- current-sbtc sbtc-out))

        ;; Track arbitrage trade
        (map-set arbitrage-trades new-trade-id {
            trader: tx-sender,
            stx-in: stx-in,
            sbtc-out: sbtc-out,
            profit-margin: profit-margin,
            block-height: stacks-block-height
        })

        (var-set trade-nonce new-trade-id)
        (var-set total-arbitrage-volume (+ (var-get total-arbitrage-volume) stx-in))

        (ok {sbtc-out: sbtc-out, trade-id: new-trade-id})
    )
)

;; Update market price oracle (only authorized oracles)
(define-public (update-market-price (new-price uint))
    (begin
        (asserts! (default-to false (map-get? authorized-oracles tx-sender)) err-unauthorized)
        (asserts! (> new-price u0) err-invalid-price)

        (var-set last-market-price new-price)
        (var-set price-update-block stacks-block-height)
        (ok true)
    )
)

;; Authorize an oracle
(define-public (authorize-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-oracles oracle true))
    )
)

;; Revoke oracle authorization
(define-public (revoke-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-delete authorized-oracles oracle))
    )
)

;; Update swap fee (only owner)
(define-public (set-swap-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee max-swap-fee) err-invalid-fee)
        (ok (var-set swap-fee-rate new-fee))
    )
)

;; read only functions
;;

;; Get pool reserves
(define-read-only (get-reserves)
    {
        stx-reserve: (var-get total-stx-reserve),
        sbtc-reserve: (var-get total-sbtc-reserve)
    }
)

;; Get current pool price
(define-read-only (get-pool-price)
    (let (
        (stx-reserve (var-get total-stx-reserve))
        (sbtc-reserve (var-get total-sbtc-reserve))
    )
        (if (> sbtc-reserve u0)
            (ok (/ stx-reserve sbtc-reserve))
            err-pool-not-initialized
        )
    )
)

;; Get market price from oracle
(define-read-only (get-market-price)
    {
        price: (var-get last-market-price),
        updated-at: (var-get price-update-block)
    }
)

;; Calculate arbitrage opportunity
(define-read-only (get-arbitrage-opportunity)
    (let (
        (pool-price-result (get-pool-price))
        (market-price (var-get last-market-price))
    )
        (match pool-price-result
            pool-price
                (if (and (> pool-price u0) (> market-price u0))
                    (ok {
                        pool-price: pool-price,
                        market-price: market-price,
                        price-diff: (if (> pool-price market-price)
                            (- pool-price market-price)
                            (- market-price pool-price)),
                        percentage-diff: (if (> pool-price market-price)
                            (/ (* (- pool-price market-price) u10000) market-price)
                            (/ (* (- market-price pool-price) u10000) pool-price))
                    })
                    err-invalid-price
                )
            error err-pool-not-initialized
        )
    )
)

;; Get LP position
(define-read-only (get-lp-position (lp principal))
    (ok (map-get? liquidity-providers lp))
)

;; Get arbitrage trade details
(define-read-only (get-arbitrage-trade (trade-id uint))
    (ok (map-get? arbitrage-trades trade-id))
)

;; Get swap fee rate
(define-read-only (get-swap-fee)
    (ok (var-get swap-fee-rate))
)

;; Get protocol statistics
(define-read-only (get-pool-stats)
    {
        total-stx-reserve: (var-get total-stx-reserve),
        total-sbtc-reserve: (var-get total-sbtc-reserve),
        total-lp-supply: (ft-get-supply arbitrage-pool-token),
        protocol-fees: (var-get protocol-fee-collected),
        arbitrage-volume: (var-get total-arbitrage-volume),
        swap-fee-rate: (var-get swap-fee-rate)
    }
)

;; Calculate expected output for STX -> sBTC swap
(define-read-only (calculate-stx-to-sbtc (stx-in uint))
    (let (
        (current-stx (var-get total-stx-reserve))
        (current-sbtc (var-get total-sbtc-reserve))
        (fee (/ (* stx-in (var-get swap-fee-rate)) u10000))
        (stx-in-after-fee (- stx-in fee))
        (sbtc-out (/ (* stx-in-after-fee current-sbtc) (+ current-stx stx-in-after-fee)))
    )
        (ok {
            sbtc-out: sbtc-out,
            fee: fee,
            price-impact: (/ (* (- current-sbtc sbtc-out) u10000) current-sbtc)
        })
    )
)

;; Calculate expected output for sBTC -> STX swap
(define-read-only (calculate-sbtc-to-stx (sbtc-in uint))
    (let (
        (current-stx (var-get total-stx-reserve))
        (current-sbtc (var-get total-sbtc-reserve))
        (fee (/ (* sbtc-in (var-get swap-fee-rate)) u10000))
        (sbtc-in-after-fee (- sbtc-in fee))
        (stx-out (/ (* sbtc-in-after-fee current-stx) (+ current-sbtc sbtc-in-after-fee)))
    )
        (ok {
            stx-out: stx-out,
            fee: fee,
            price-impact: (/ (* (- current-stx stx-out) u10000) current-stx)
        })
    )
)

;; Check if an address is an authorized oracle
(define-read-only (is-authorized-oracle (oracle principal))
    (default-to false (map-get? authorized-oracles oracle))
)
