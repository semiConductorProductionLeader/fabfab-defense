package com.factoryjam.fabbilling

import android.os.Handler
import android.os.Looper
import android.util.Log
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.BillingClient.ProductType
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.ConsumeParams
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import org.json.JSONArray
import org.json.JSONObject

/**
 * 안드로이드 결제 (구현사항 215 §5): Google Play 결제 라이브러리 9.
 * iOS FabBilling(215 §4)과 같은 메서드·신호 (215 §3-1):
 * - products_loaded(json)            상품 현지 가격 `[{"id": 스토어 id, "price": "₩1,200"}]`
 * - purchase_done(id, ok, receipt, code)  결제 버튼 결과 (영수증 "google:" + 구매 토큰)
 * - unfinished_found(id, receipt)    끝내지 않은 거래 (시작·복원·기다리지 않던 결제)
 * 거래는 서버 지급 뒤 finish가 끝낸다 (소모성 consume, 비소모성 acknowledge).
 *
 * 상태는 모두 메인(UI) 스레드에서만 만진다. 결제 라이브러리 콜백은 다른 스레드에서 올 수 있어 main.post로 옮긴다.
 */
class FabBillingPlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private const val TAG = "FabBilling"
        private const val RECEIPT_PREFIX = "google:"
    }

    private val main = Handler(Looper.getMainLooper())
    private var client: BillingClient? = null
    private var storeIds: List<String> = emptyList()
    private var consumables: Set<String> = emptySet()
    private val details = HashMap<String, ProductDetails>()
    /** 이번 실행에서 본 구매 (구매 토큰 → 구매). finish가 인정 여부를 본다 */
    private val seen = HashMap<String, Purchase>()
    /** 이미 알린 구매 토큰. 같은 거래는 한 번만 알린다 (복원은 예외, 215 §4-2와 같게) */
    private val reported = HashSet<String>()
    /** 결제 창을 띄운 상품 (결과를 purchase_done으로 돌려줄 것) */
    private var pendingId: String? = null

    override fun getPluginName() = "FabBilling"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("products_loaded", String::class.java),
        SignalInfo("purchase_done", String::class.java, java.lang.Boolean::class.java, String::class.java, String::class.java),
        SignalInfo("unfinished_found", String::class.java, String::class.java),
    )

    // ---- Godot이 부르는 메서드 (Godot 스레드) → 메인 스레드로 ----

    /** 스토어 연결 → 상품 정보 → 끝나지 않은 거래 찾기. PackedStringArray는 String[]로 온다 */
    @UsedByGodot
    fun start(storeIds: Array<String>, consumableIds: Array<String>) {
        val ids = storeIds.toList()
        val cons = consumableIds.toSet()
        onMain("start") {
            this.storeIds = ids
            this.consumables = cons
            val c = client ?: createClient()
            if (c == null) return@onMain
            if (c.isReady) {
                loadProducts { queryPurchases(restore = false) }
            } else {
                connect(c)
            }
        }
    }

    @UsedByGodot
    fun purchase(storeId: String) {
        onMain("purchase", onError = { done(storeId, false, "", "FAILED") }) {
            val c = client
            if (c == null) {
                Log.w(TAG, "purchase $storeId: not started")
                done(storeId, false, "", "UNAVAILABLE")
                return@onMain
            }
            val d = details[storeId]
            if (d != null) {
                launch(c, d)
                return@onMain
            }
            // 받은 상품 정보가 없으면 한 번 더 조회 (iOS 215 §4-2와 같게). 끊겨 있으면 자동 다시 연결이 붙인다
            queryDetails(listOf(storeId)) { ok ->
                val again = details[storeId]
                if (again != null) {
                    launch(c, again)
                } else {
                    Log.w(TAG, "purchase $storeId: no product details (query ok=$ok)")
                    done(storeId, false, "", "UNAVAILABLE")
                }
            }
        }
    }

    /** 서버 지급 뒤에만 부른다. 실패는 로그만 — 다음 시작의 조회가 다시 준다 */
    @UsedByGodot
    fun finish(storeId: String, receipt: String, consumable: Boolean) {
        onMain("finish") {
            val c = client
            if (c == null) {
                Log.w(TAG, "finish $storeId: not started")
                return@onMain
            }
            if (!receipt.startsWith(RECEIPT_PREFIX)) {
                Log.w(TAG, "finish $storeId: not a google receipt")
                return@onMain
            }
            val token = receipt.substring(RECEIPT_PREFIX.length)
            if (consumable) {
                val params = ConsumeParams.newBuilder().setPurchaseToken(token).build()
                c.consumeAsync(params) { r, _ ->
                    main.post {
                        if (r.responseCode == BillingResponseCode.OK) seen.remove(token)
                        log("consume $storeId", r)
                    }
                }
            } else {
                // 이번 실행에서 본 구매가 이미 인정됐으면 건너뛴다. 모르는 토큰이면 그래도 인정을 부른다
                if (seen[token]?.isAcknowledged == true) {
                    Log.i(TAG, "acknowledge $storeId: already acknowledged")
                    return@onMain
                }
                val params = AcknowledgePurchaseParams.newBuilder().setPurchaseToken(token).build()
                c.acknowledgePurchase(params) { r ->
                    main.post {
                        if (r.responseCode == BillingResponseCode.OK) seen.remove(token)
                        log("acknowledge $storeId", r)
                    }
                }
            }
        }
    }

    /** 구매 복원 (215 §3-5): 모든 PURCHASED 구매를 unfinished_found로 (인정된 광고 제거 포함) */
    @UsedByGodot
    fun restore() {
        onMain("restore") {
            if (client == null) {
                Log.w(TAG, "restore: not started")
                return@onMain
            }
            queryPurchases(restore = true)
        }
    }

    /**
     * 앱으로 돌아올 때 끝나지 않은 거래를 다시 찾는다 (최종 리뷰 M5): 켤 때 연결이 안 됐거나 서버 확인이 안 된(VERIFY_UNAVAILABLE)
     * 거래를 다음 콜드 스타트까지 두면, 구글이 3일 뒤 자동 환불할 수 있다. 결제 창이 떠 있는 동안(pendingId)은 건너뛴다 —
     * 결과는 onPurchasesUpdated가 준다. 같은 영수증 중복은 게임(MetaContext)과 서버(dup)가 막는다.
     */
    override fun onMainResume() {
        super.onMainResume()
        onMain("resume") {
            if (client == null || storeIds.isEmpty() || pendingId != null) return@onMain
            if (details.isEmpty()) {
                loadProducts { queryPurchases(restore = false, again = true) }
            } else {
                queryPurchases(restore = false, again = true)
            }
        }
    }

    override fun onMainDestroy() {
        try {
            client?.endConnection()
        } catch (e: Exception) {
            Log.w(TAG, "endConnection failed", e)
        }
        client = null
        super.onMainDestroy()
    }

    // ---- 내부 (메인 스레드) ----

    private fun createClient(): BillingClient? {
        val act = activity
        if (act == null) {
            Log.w(TAG, "no activity")
            return null
        }
        val c = BillingClient.newBuilder(act.applicationContext)
            .setListener(PurchasesUpdatedListener { r, list -> main.post { onPurchasesUpdated(r, list) } })
            .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
            // 연결이 끊긴 뒤 API를 부르면 라이브러리가 스스로 다시 연결한다
            .enableAutoServiceReconnection()
            .build()
        client = c
        return c
    }

    private fun connect(c: BillingClient) {
        c.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(r: BillingResult) {
                main.post {
                    log("setup", r)
                    // 실패해도 앱은 그대로 — 결제 버튼이 UNAVAILABLE (자동 다시 연결이 다음 호출에 붙인다)
                    if (r.responseCode == BillingResponseCode.OK) {
                        loadProducts { queryPurchases(restore = false) }
                    }
                }
            }

            override fun onBillingServiceDisconnected() {
                Log.w(TAG, "service disconnected")
            }
        })
    }

    /** 상품 정보를 받고 products_loaded, 끝나면 next */
    private fun loadProducts(next: () -> Unit) {
        queryDetails(storeIds) { _ ->
            val arr = JSONArray()
            for (id in storeIds) {
                val price = details[id]?.oneTimePurchaseOfferDetails?.formattedPrice ?: continue
                arr.put(JSONObject().put("id", id).put("price", price))
            }
            emit("products_loaded", arr.toString())
            next()
        }
    }

    /** 상품 정보를 받아 details에 넣는다. done(ok)는 메인 스레드에서 늘 한 번 */
    private fun queryDetails(ids: List<String>, done: (Boolean) -> Unit) {
        val c = client
        if (c == null || ids.isEmpty()) {
            done(false)
            return
        }
        val products = ids.map {
            QueryProductDetailsParams.Product.newBuilder().setProductId(it).setProductType(ProductType.INAPP).build()
        }
        val params = QueryProductDetailsParams.newBuilder().setProductList(products).build()
        try {
            c.queryProductDetailsAsync(params) { r, result ->
                main.post {
                    log("product details", r)
                    if (r.responseCode == BillingResponseCode.OK) {
                        for (d in result.productDetailsList) details[d.productId] = d
                        if (result.unfetchedProductList.isNotEmpty()) {
                            Log.w(TAG, "unfetched: ${result.unfetchedProductList.map { it.productId }}")
                        }
                    }
                    done(r.responseCode == BillingResponseCode.OK)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "queryProductDetails failed", e)
            done(false)
        }
    }

    /**
     * 끝내지 않은 거래 찾기.
     * 시작(restore = false): 소모성은 PURCHASED 모두(소비 전), 비소모성은 PURCHASED이고 아직 인정 안 된 것.
     * 복원(restore = true): PURCHASED 모두, 이미 알린 것도 다시.
     * 다시 찾기(again = true, 앱으로 돌아옴): 시작과 같은 것을, 이미 알린 것도 다시.
     */
    private fun queryPurchases(restore: Boolean, again: Boolean = false) {
        val c = client ?: return
        val params = QueryPurchasesParams.newBuilder().setProductType(ProductType.INAPP).build()
        try {
            c.queryPurchasesAsync(params) { r, list ->
                main.post {
                    log(if (restore) "restore query" else "purchases query", r)
                    if (r.responseCode != BillingResponseCode.OK) return@post
                    for (p in list) {
                        if (p.purchaseState != Purchase.PurchaseState.PURCHASED) continue
                        seen[p.purchaseToken] = p
                        for (id in p.products) {
                            val report = restore || (id in storeIds && (id in consumables || !p.isAcknowledged))
                            if (report) unfinished(id, p, force = restore || again)
                        }
                    }
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "queryPurchases failed", e)
        }
    }

    private fun launch(c: BillingClient, d: ProductDetails) {
        val act = activity
        if (act == null) {
            Log.w(TAG, "purchase ${d.productId}: no activity")
            done(d.productId, false, "", "FAILED")
            return
        }
        val params = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(d).build()))
            .build()
        pendingId = d.productId
        val r = try {
            c.launchBillingFlow(act, params)
        } catch (e: Exception) {
            Log.w(TAG, "launchBillingFlow failed", e)
            pendingId = null
            done(d.productId, false, "", "FAILED")
            return
        }
        log("launch ${d.productId}", r)
        if (r.responseCode != BillingResponseCode.OK) {
            pendingId = null
            done(d.productId, false, "", code(r))
        }
    }

    /** 구매 알림: 결제 창 결과, 보류 결제 승인, 밖(플레이 스토어)에서 산 것 */
    private fun onPurchasesUpdated(r: BillingResult, list: List<Purchase>?) {
        log("purchases updated", r)
        val pending = pendingId
        if (r.responseCode != BillingResponseCode.OK) {
            if (pending != null) {
                pendingId = null
                done(pending, false, "", code(r))
            }
            return
        }
        if (list.isNullOrEmpty()) {
            if (pending != null) {
                pendingId = null
                done(pending, false, "", "FAILED")
            }
            return
        }
        for (p in list) {
            seen[p.purchaseToken] = p
            for (id in p.products) {
                when (p.purchaseState) {
                    Purchase.PurchaseState.PURCHASED -> {
                        if (id == pendingId) {
                            pendingId = null
                            reported.add(p.purchaseToken)
                            done(id, true, RECEIPT_PREFIX + p.purchaseToken, "")
                        } else {
                            unfinished(id, p, force = false)
                        }
                    }
                    Purchase.PurchaseState.PENDING -> {
                        // 승인되면 PURCHASED로 다시 알리거나 다음 시작의 조회로 온다
                        if (id == pendingId) {
                            pendingId = null
                            done(id, false, "", "PENDING")
                        } else {
                            Log.i(TAG, "pending purchase $id")
                        }
                    }
                    else -> Log.i(TAG, "purchase $id state ${p.purchaseState}")
                }
            }
        }
    }

    private fun unfinished(id: String, p: Purchase, force: Boolean) {
        val fresh = reported.add(p.purchaseToken)
        if (!fresh && !force) return
        emit("unfinished_found", id, RECEIPT_PREFIX + p.purchaseToken)
    }

    /** 결제 라이브러리 응답 → 215 §3-1 실패 코드 */
    private fun code(r: BillingResult): String = when (r.responseCode) {
        BillingResponseCode.USER_CANCELED -> "CANCELLED"
        BillingResponseCode.ITEM_ALREADY_OWNED -> "ALREADY_OWNED"
        BillingResponseCode.SERVICE_DISCONNECTED,
        BillingResponseCode.SERVICE_UNAVAILABLE,
        BillingResponseCode.BILLING_UNAVAILABLE,
        BillingResponseCode.ITEM_UNAVAILABLE -> "UNAVAILABLE"
        else -> "FAILED"
    }

    private fun done(id: String, ok: Boolean, receipt: String, code: String) {
        emit("purchase_done", id, ok, receipt, code)
    }

    /** 신호는 Godot 스레드에서 (187과 같다) */
    private fun emit(name: String, vararg args: Any) {
        runOnRenderThread { emitSignal(name, *args) }
    }

    /** 메인 스레드에서 돌린다. UI 스레드에서 던지면 앱이 죽으므로 잡아서 로그 (+ onError) */
    private fun onMain(what: String, onError: (() -> Unit)? = null, block: () -> Unit) {
        main.post {
            try {
                block()
            } catch (e: Exception) {
                Log.w(TAG, "$what failed", e)
                onError?.invoke()
            }
        }
    }

    private fun log(what: String, r: BillingResult) {
        if (r.responseCode == BillingResponseCode.OK) {
            Log.i(TAG, "$what: OK")
        } else {
            Log.w(TAG, "$what: ${r.responseCode} ${r.debugMessage}")
        }
    }
}
