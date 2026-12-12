package com.owlorchard.hexchess

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlin.random.Random
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/// A game with someone nearby, over Bluetooth, from looking for them to the last move: Join ›
/// Bluetooth on two devices, with no code, server or internet. (On the iPhone also with someone on
/// a FaceTime call, over SharePlay, `isSharePlay`: the same game, the call in Bluetooth's place.
/// Android has no FaceTime, so here it is always false.)
///
/// Everyone looking says hello to everyone in reach (`NearbyLink`), with a random token and the
/// device they have chosen. Each puts the tokens of those still looking in order, its own among
/// them, and chooses its neighbour: the first with the second, the third with the fourth, and so
/// on, so that a choice depends only on who is looking, never on the others' choices, which could
/// go round in a circle for ever. A device keeps its choice while that device chooses it back.
/// The two are paired once each knows the other has heard it choose: a hello carries its number
/// and the number of the partner's last hello heard, and a device pairs only when its partner has
/// heard a hello sent since it chose them. Without that, a hello heard late from someone who has
/// since chosen another would pair a device on its own. A paired device says so, and the others
/// leave it out. The lower token plays White, in the variant White last chose in the menu if
/// Black's device can play it, and Gliński's if not.
///
/// After that, every message about the game carries all its moves (`NearbyMessage`), so one heard
/// twice, or lost when a link drops and is made again, costs nothing: the next puts it right, and a
/// device that comes back catches up. `NearbyMode` waits on this for the other side's moves and
/// `NearbyReaction` hands it this device's, as for an online game. A player who gives the game up
/// says so in place of the moves, with them, from then on (`resign()`).
///
/// A paired device also sends its player's photo, if it has one, to its partner: there is no server
/// to fetch it from. It goes once on pairing, and again each time a link is made, in case it was
/// lost with the last one.
///
/// Main thread only, as the Swift's is `@MainActor`. What a view reads is snapshot state, as the
/// Swift's is `@Observable`.
///
/// - Parameters:
///   - token: the token the link advertises, if it does (`BluetoothLink`).
///   - name: the name this player goes by, for the other player to see.
///   - photo: this player's photo as it is sent (`NearbyPhoto`), if they have one.
///   - variant: the one chosen in the menu, played if this device turns out to be White's.
///   - scope: where the goodbye's moment is waited out (the Swift's `Task`).
class NearbyMatch(
    val token: String = newToken(),
    private val name: String?,
    private val photo: ByteArray? = null,
    variant: Variant,
    private val link: NearbyLink,
    /// Played over a FaceTime call rather than Bluetooth.
    val isSharePlay: Boolean = false,
    private val scope: CoroutineScope = Platform.scope,
) {
    private val chosenVariant: Variant = variant
    /// Someone has been found, and the side, variant and name below are theirs to keep.
    var isPaired by mutableStateOf(false)
        private set

    /// Why Bluetooth cannot look, if it cannot.
    var trouble by mutableStateOf<NearbyTrouble?>(null)
        private set

    /// The side played on this device.
    var side by mutableStateOf(Side.white)
        private set
    var variant by mutableStateOf(Variant.glinski)
        private set

    /// The name the other player goes by, if they have one.
    var opponentName by mutableStateOf<String?>(null)
        private set

    /// The other player's photo, a small JPEG, once it has arrived, if they have one.
    var opponentPhoto by mutableStateOf<ByteArray?>(null)
        private set

    /// The other player has left the game.
    var opponentLeft by mutableStateOf(false)
        private set

    /// The side that has given the game up, if either has.
    var resigned by mutableStateOf<Side?>(null)
        private set

    /// Everyone else in reach is already playing someone: on a group FaceTime call, whoever
    /// joins after the first two.
    var isFull by mutableStateOf(false)
        private set

    /// The game's moves, as far as this device knows them.
    var moves: List<Move> = emptyList()
        private set

    /// The last hello from each device in reach that is looking.
    private val heard = mutableMapOf<String, NearbyMessage>()

    /// Devices that said goodbye: a hello of theirs heard late is not them back.
    private val gone = mutableSetOf<String>()
    private var partner: String? = null

    /// How many hellos this device has said.
    private var said = 0

    /// The number of the hello that first chose `partner`, or that paired with them.
    private var choseAt = 0

    /// The `seen` of the last hello said.
    private var reported: Int? = null
    private var hasLeft = false

    /// Told whenever there are more moves, or the game was given up.
    private val listeners = mutableSetOf<Channel<Unit>>()

    /// Starts looking. The first time, this is what has the system ask about Bluetooth.
    fun start() {
        link.onReceive = { received(it) }
        link.onLink = { linked() }
        link.onGone = { lost(it) }
        link.onTrouble = { troubled(it) }
        link.start()
        sayHello()
    }

    // MARK: - Playing

    /// The move after `moves`, once the other device has sent it. Nil if the match is left first.
    suspend fun move(after: List<Move>): Move? {
        val updates = updates()
        try {
            for (update in updates) {
                val known = moves
                if (known.size > after.size && known.startsWith(after)) return known[after.size]
            }
            return null
        } finally {
            listeners.remove(updates)
        }
    }

    /// The game's moves, the last of them made here.
    fun send(moves: List<Move>) {
        this.moves = moves.toList()
        sendGame()
    }

    /// The player here gives the game up.
    fun resign() {
        if (!isPaired || hasLeft || resigned != null) return
        resigned = side
        sendGame()
        changed()
    }

    /// How the game ended, once either player has given it up. Not before `moves` are all of the
    /// game this device knows, so that the board has the last move first. Nil if the match is
    /// left first.
    suspend fun ending(after: List<Move>): Outcome? {
        val updates = updates()
        try {
            for (update in updates) {
                val resigned = resigned ?: continue
                if (moves.size > after.size) continue
                return Outcome.resignation(winner = resigned.opponent)
            }
            return null
        } finally {
            listeners.remove(updates)
        }
    }

    /// The game screen is closing, or Join stopped looking. Says goodbye, then lets go of
    /// Bluetooth once that has had a moment to go out.
    fun leave() {
        if (hasLeft) return
        hasLeft = true
        link.send(NearbyMessage(NearbyMessage.Kind.bye, from = token, partner = if (isPaired) partner else null).data)
        for (listener in listeners.toList()) listener.close()
        listeners.clear()
        val link = link
        scope.launch {
            delay(1000)
            link.stop()
        }
    }

    // MARK: - What the others say

    private fun linked() {
        if (hasLeft) return
        sayHello()
        if (isPaired) {
            sendGame()
            sendPhoto()
        }
    }

    /// The link has lost a device that said no goodbye. The partner is gone until it is heard from
    /// again; anyone else is forgotten.
    private fun lost(sender: String) {
        if (hasLeft) return
        heard.remove(sender)
        if (isPaired) {
            if (sender == partner) opponentLeft = true
        } else {
            choose()
        }
    }

    private fun troubled(trouble: NearbyTrouble?) {
        this.trouble = trouble
        if (trouble == NearbyTrouble.ended && isPaired) opponentLeft = true
    }

    private fun received(data: ByteArray) {
        if (hasLeft) return
        val message = NearbyMessage(data) ?: return
        if (message.sender == token || message.sender in gone) return
        // Back, after the link lost them.
        if (isPaired && message.sender == partner) opponentLeft = false
        when (message.kind) {
            NearbyMessage.Kind.hello -> {
                // One heard twice, or after a newer one, over a second link.
                val last = heard[message.sender]
                if (last != null && (message.number ?: 0) <= (last.number ?: 0)) return
                heard[message.sender] = message
                if (isPaired) {
                    if (message.sender != partner) return
                    // The partner, not yet sure of this device, or back in reach: tell them again,
                    // and catch them up.
                    if ((message.seen ?: 0) < choseAt) sayHello()
                    sendGame()
                } else {
                    isFull = heard.values.count { it.paired == true && it.partner != token } >= 2
                    choose()
                }
            }
            NearbyMessage.Kind.moves, NearbyMessage.Kind.resign -> {
                if (!isPaired || message.sender != partner || message.partner != token) return
                val theirs = moves(message) ?: return
                val hasGivenUp = message.kind == NearbyMessage.Kind.resign && resigned == null
                if (hasGivenUp) resigned = side.opponent
                if (theirs.size > moves.size && theirs.startsWith(moves)) {
                    moves = theirs
                    changed()
                } else if (hasGivenUp) {
                    changed()
                } else if (moves.size > theirs.size && moves.startsWith(theirs)) {
                    // They missed one of ours.
                    sendGame()
                }
            }
            NearbyMessage.Kind.photo -> {
                // Perhaps before this device knows it is paired, so only the choice is asked for.
                if (message.sender != partner || message.partner != token) return
                val theirs = message.photo ?: return
                if (!NearbyPhoto.accepts(theirs) || theirs.contentEquals(opponentPhoto)) return
                opponentPhoto = theirs
            }
            NearbyMessage.Kind.bye -> {
                heard.remove(message.sender)
                gone.add(message.sender)
                if (isPaired) {
                    // Perhaps before it knew it was paired.
                    if (message.sender == partner) opponentLeft = true
                } else {
                    choose()
                }
            }
        }
    }

    /// Chooses whom to play, and says so if that changed, or if there is a newer hello of theirs to
    /// say was heard. Keeps the choice while they choose this device back; otherwise its neighbour
    /// among those looking, in the order of their tokens.
    private fun choose() {
        val kept = partner?.let { heard[it] }?.partner == token
        val choice = if (kept) partner else neighbour
        if (choice != partner) {
            partner = choice
            opponentPhoto = null
            sayHello()
            choseAt = said
        } else if (seen != reported) {
            sayHello()
        }
        // They chose this device, and have heard it choose them.
        val theirs = choice?.let { heard[it] } ?: return
        if (theirs.partner == token && (theirs.seen ?: 0) >= choseAt) pair(with = theirs)
    }

    /// The first of those looking goes with the second, the third with the fourth, and so on. Nil
    /// for the last of an odd number.
    private val neighbour: String?
        get() {
            val looking = (heard.values.filter { it.paired != true }.map { it.sender } + token).sorted()
            val place = looking.indexOf(token)
            if (place < 0) return null
            val other = if (place % 2 == 0) place + 1 else place - 1
            return looking.getOrNull(other)
        }

    /// The number of the partner's last hello, if it chose this device.
    private val seen: Int?
        get() = partner?.let { heard[it] }?.let { if (it.partner == token) it.number else null }

    private fun pair(with: NearbyMessage) {
        val hello = with
        side = if (token < hello.sender) Side.white else Side.black
        val mine = Pair(chosenVariant.id.rawValue, playable)
        val theirs = Pair(hello.variant ?: "", hello.variants ?: emptyList())
        val (white, black) = if (side == Side.white) Pair(mine, theirs) else Pair(theirs, mine)
        val agreed = if (black.second.contains(white.first)) Variant.withID(Variant.ID(rawValue = white.first)) else null
        variant = agreed ?: Variant.glinski
        opponentName = hello.name
        isPaired = true
        // So that the partner, who may not be sure of this device yet, is.
        sayHello()
        choseAt = said
        sendPhoto()
    }

    // MARK: - Saying

    private fun sayHello() {
        if (hasLeft) return
        said += 1
        reported = seen
        link.send(
            NearbyMessage(
                NearbyMessage.Kind.hello, from = token, number = said, partner = partner, seen = reported,
                paired = if (isPaired) true else null, name = name, variant = chosenVariant.id.rawValue,
                variants = playable,
            ).data,
        )
    }

    /// Every move of the game so far, and that this player has given it up, if they have.
    private fun sendGame() {
        val partner = partner
        if (!isPaired || hasLeft || partner == null) return
        val texts = moves.map { MoveText.text(it, variant) }
        val kind = if (resigned == side) NearbyMessage.Kind.resign else NearbyMessage.Kind.moves
        link.send(NearbyMessage(kind, from = token, partner = partner, moves = texts).data)
    }

    private fun changed() {
        for (listener in listeners.toList()) listener.trySend(Unit)
    }

    private fun sendPhoto() {
        val partner = partner
        if (!isPaired || hasLeft || partner == null || photo == null) return
        link.send(NearbyMessage(NearbyMessage.Kind.photo, from = token, partner = partner, photo = photo).data)
    }

    /// Nil if any of them cannot be read.
    private fun moves(message: NearbyMessage): List<Move>? {
        val texts = message.moves ?: return null
        return runCatching { texts.map { MoveText.move(it, variant) } }.getOrNull()
    }

    /// Now, for the game as it stands, then each time it changes: more moves, or given up. Only
    /// the newest matters. Whoever asks takes it out of `listeners` when done.
    private fun updates(): Channel<Unit> {
        val channel = Channel<Unit>(Channel.CONFLATED)
        if (hasLeft) {
            channel.close()
            return channel
        }
        listeners.add(channel)
        channel.trySend(Unit)
        return channel
    }

    companion object {
        /// Sixteen hex digits, so two devices never draw the same.
        ///
        /// - Parameter preferring: the side this device would sooner play, as after a game it
        ///   played the other. The lower token plays White, so the digits begin low or high to suit.
        fun newToken(preferring: Side? = null): String {
            val token = String.format("%016x", Random.nextLong())
            val side = preferring ?: return token
            return (if (side == Side.white) "0" else "f") + token.drop(1)
        }

        /// Only Gliński's while switching variants is off (`VariantPicker`), so that a partner on a
        /// build that can choose another does not bring it here.
        private val playable: List<String>
            get() = listOf(Variant.glinski.id.rawValue)
        // Variant.all.map { it.id.rawValue }
    }
}

/// The Swift's `known.starts(with: moves)`.
private fun <T> List<T>.startsWith(other: List<T>): Boolean = size >= other.size && subList(0, other.size) == other
