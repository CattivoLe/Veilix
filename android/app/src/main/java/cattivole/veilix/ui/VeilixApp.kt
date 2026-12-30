package cattivole.veilix.ui

import android.app.Activity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import cattivole.veilix.ui.contacts.ContactsModel
import cattivole.veilix.ui.contacts.ContactsPasswordDialog
import cattivole.veilix.ui.contacts.ContactsScreen
import cattivole.veilix.ui.contacts.PairingScreen
import cattivole.veilix.ui.contacts.ProtectionScreen
import cattivole.veilix.ui.invite.InviteSheet

/** The main screen, or one of the contacts screens in its place. */
@Composable
fun VeilixApp(vm: MainViewModel) {
    val contacts = vm.contacts

    // Here rather than on a screen: contacts are also opened by "Decrypt".
    val confirmOwner = rememberLauncherForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { result -> vm.ownerPrompt.onResult(result.resultCode == Activity.RESULT_OK) }
    LaunchedEffect(vm.ownerPrompt.pendingIntent) {
        val intent = vm.ownerPrompt.pendingIntent ?: return@LaunchedEffect
        vm.ownerPrompt.onLaunched()
        confirmOwner.launch(intent)
    }

    // Over whatever screen asked, which stays as it is.
    var isInviting by rememberSaveable { mutableStateOf(false) }
    val invite = { isInviting = true }

    // Keeps the main screen's scroll position while it's away.
    val states = rememberSaveableStateHolder()
    when (contacts.screen) {
        null -> states.SaveableStateProvider("main") { MainScreen(vm = vm, onInvite = invite) }
        else -> {
            BackHandler(enabled = !contacts.isBusy, onBack = contacts::back)
            when (contacts.screen) {
                ContactsModel.Screen.PAIRING -> PairingScreen(contacts, invite)
                ContactsModel.Screen.PROTECTION -> ProtectionScreen(contacts)
                else -> ContactsScreen(contacts, invite)
            }
        }
    }

    if (contacts.access == ContactsModel.Access.NEEDS_PASSWORD) ContactsPasswordDialog(contacts)
    if (isInviting) InviteSheet(onDismiss = { isInviting = false })
}
