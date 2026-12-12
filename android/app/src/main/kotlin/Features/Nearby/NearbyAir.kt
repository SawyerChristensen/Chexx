package com.owlorchard.hexchess

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.yield

/// Devices in one room, in memory: what each says reaches every other one that has started, a
/// moment later, in the order it was said. For the tests, and for UI tests, where someone in the
/// room is always looking too (`NearbyLobby.pretend`).
///
/// - Parameter scope: where the deliveries are made, one after another: the main thread's, as
///   the Swift's is `@MainActor`.
class NearbyAir(private val scope: CoroutineScope = Platform.scope) {
    private val links = mutableListOf<AirLink>()
    private val deliveries = ArrayDeque<() -> Unit>()
    private var isDelivering = false

    fun link(): AirLink {
        val link = AirLink(air = this)
        links.add(link)
        return link
    }

    /// Every delivery so far has arrived, and every reply to it, and so on.
    suspend fun settle() {
        while (isDelivering || deliveries.isNotEmpty()) yield()
    }

    internal fun joined(newcomer: AirLink) {
        for (link in links.toList()) {
            if (link === newcomer || !link.isOn) continue
            later { link.onLink?.invoke() }
            later { newcomer.onLink?.invoke() }
        }
    }

    internal fun say(data: ByteArray, from: AirLink) {
        for (link in links.toList()) {
            if (link === from || !link.isOn) continue
            later { if (link.isOn) link.onReceive?.invoke(data) }
        }
    }

    /// In order, each after whatever was said before it.
    private fun later(delivery: () -> Unit) {
        deliveries.addLast(delivery)
        if (isDelivering) return
        isDelivering = true
        scope.launch {
            while (deliveries.isNotEmpty()) {
                deliveries.removeFirst()()
                yield()
            }
            isDelivering = false
        }
    }
}

/// One device's way into a `NearbyAir`.
class AirLink internal constructor(air: NearbyAir) : NearbyLink {
    override var onReceive: ((ByteArray) -> Unit)? = null
    override var onLink: (() -> Unit)? = null
    override var onGone: ((String) -> Unit)? = null
    override var onTrouble: ((NearbyTrouble?) -> Unit)? = null
    var isOn = false
        private set

    // The Swift holds its air weakly, and whoever made the air keeps it; here the garbage
    // collector takes a room and its links together, so the link may hold it.
    private val air: NearbyAir = air

    override fun start() {
        if (isOn) return
        isOn = true
        air.joined(this)
    }

    override fun send(data: ByteArray) {
        if (!isOn) return
        air.say(data, from = this)
    }

    override fun stop() {
        isOn = false
    }
}
