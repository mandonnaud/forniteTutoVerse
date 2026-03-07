# CODE par Adsl Houba - Samuel Mandonnaud
# https://youtu.be/m474rtGf2ik

# ! Depuis la vidéo j'ai ajouter la variaible ModificationEnCours 
# ! Quand le script modifie l'état des boutons d'achat, il déclenche les événements associés
# ! La variable ModificationEnCours permet d'ignorer les événements créer par les setState

using { /Fortnite.com/Devices }
using { /Fortnite.com/Characters }
using { /Fortnite.com/Playspaces }
using { /Verse.org/Simulation }
using { /UnrealEngine.com/Temporary/Diagnostics }
using { /Verse.org/Verse }

secret_struct := struct<concrete>:
    @editable BoutonSecret : button_device = button_device{}
    @editable TrackerSecret : tracker_device = tracker_device{}
    @editable SwitchAchatSecret : []switch_device = array{}
    @editable GranterSecret : item_granter_device = item_granter_device{}
    @editable ConditionalCheckSecret : conditional_button_device = conditional_button_device{}
    @editable Name : string = ""

# Le {SecretName} dans la chaîne sera remplacé dynamiquement
MsgSecretDecouvert<localizes>(SecretName : string) : message = "Un joueur a trouvé le secret {SecretName} ! Cherchez bien..."
MsgAccesRefuseV2<localizes>(SecretName : string) : message = "Accès refusé, secret {SecretName} non découvert"
MsgDejaDecouvertParToi<localizes>(SecretName : string) : message = "Un joueur est retourné au Secret {SecretName} !"
MsgInventairePleinV2<localizes> : message = "Votre inventaire est plein ! Vous ne pouvez pas recevoir cet objet."



secret_handler := class():
    SecretData : secret_struct  # On stocke les données du secret ici
    Parent : secrets_gestion # On garde une référence à ton script principal

    OnSwitchOn(Agent : agent) : void =
        Print("Bouton d'achat du secret {SecretData.Name} activé par un joueur")
        # ! Si on est en train de modifier l'état des boutons, on ne fait rien pour éviter les triggers infinis
        if (Parent.ModificationEnCours = false):
            OnAchatSecret(Agent)

    OnSwitchOff(Agent : agent) : void =
        Print("Bouton d'achat du secret {SecretData.Name} désactivé par un joueur")
        # ! Si on est en train de modifier l'état des boutons, on ne fait rien pour éviter les triggers infinis
        if (Parent.ModificationEnCours = false):
            OnAchatSecret(Agent)

    OnBoutonSecret(Agent : agent) : void =
        if (SecretData.TrackerSecret.GetValue(Agent) >= 1):
            # Ce joueur a deja trouve ce secret
            Parent.HUDGlobal.Show(Agent, MsgDejaDecouvertParToi(SecretData.Name), ?DisplayTime := 3.0)
            spawn { Parent.GrantItemAndCheck(SecretData.GranterSecret, Agent, SecretData.ConditionalCheckSecret) }
        else:           
            SecretData.TrackerSecret.Increment(Agent)
            SecretData.TrackerSecret.Save(Agent)
            # Donner l'objet au decouvreur
            spawn { Parent.ExecuteSecretSequence(Agent, SecretData.GranterSecret, SecretData.ConditionalCheckSecret, SecretData.Name) }
            Print("Secret {SecretData.Name} decouvert par un joueur !")

            # ! On signale qu'on est entrain de modifier l'état des boutons d'achat pour éviter les triggers
            set Parent.ModificationEnCours = true
            for (Switch : SecretData.SwitchAchatSecret):
                Switch.SetState(Agent, true)
            set Parent.ModificationEnCours = false

    OnAchatSecret(Agent : agent) : void =
        if (SecretData.TrackerSecret.GetValue(Agent) >= 1):
            spawn { Parent.GrantItemAndCheck(SecretData.GranterSecret, Agent, SecretData.ConditionalCheckSecret) }
            Print("Objet secret {SecretData.Name} donne au joueur")
            
            # ! On signale qu'on est entrain de modifier l'état des boutons d'achat pour éviter les triggers
            set Parent.ModificationEnCours = true
            for (Switch : SecretData.SwitchAchatSecret):
                Switch.SetState(Agent, true)
            set Parent.ModificationEnCours = false
        else:
            Parent.HUDRefus.Show(Agent, MsgAccesRefuseV2(SecretData.Name), ?DisplayTime := 3.0)
            Print("Acces refuse - Joueur n'a pas decouvert le Secret {SecretData.Name}")

            # ! On signale qu'on est entrain de modifier l'état des boutons d'achat pour éviter les triggers
            set Parent.ModificationEnCours = true
            for (Switch : SecretData.SwitchAchatSecret):
                Switch.SetState(Agent, false)
            set Parent.ModificationEnCours = false
    

# Gestionnaire des secrets de la map
# Decouverte INDIVIDUELLE : chaque joueur doit trouver le secret lui-meme
# Chaque secret = 1 bouton caché + 1 tracker (persistance par joueur) + N boutons boutique + 1 item granter
secrets_gestion := class(creative_device):

    @editable Secrets : []secret_struct = array{}

    # === HUD MESSAGES ===
    @editable HUDGlobal : hud_message_device = hud_message_device{}
    @editable HUDRefus : hud_message_device = hud_message_device{}

    var ModificationEnCours : logic = false


    # === FONCTION HELPER POUR GRANTER ET VERIFIER L'INVENTAIRE ===
    GrantItemAndCheck(Granter : item_granter_device, Agent : agent, ConditionalCheck : conditional_button_device) <suspends> : logic =

        Granter.GrantItem(Agent)

        Sleep(0.1)

        # Si le conditional_button_device n'est pas activé, c'est que l'inventaire était plein
        if (not ConditionalCheck.HasAllItems[Agent]):
            HUDRefus.Show(Agent, MsgInventairePleinV2, ?DisplayTime := 3.0)
            Print("Objet non reçu - Inventaire plein")
            return false
        return true

    # === INITIALISATION ===
    OnBegin<override>()<suspends> : void =
        Print("Secret Equilibre - Initialisation V2...")

        for (Secret : Secrets):
            Print("Secret Equilibre - Initialisation du secret : {Secret.Name}")
            Secret.TrackerSecret.LoadForAll()

            # Attendre que les donnees se chargent
            Sleep(1.0)

            Handler := secret_handler{SecretData := Secret, Parent := Self}

            Secret.BoutonSecret.InteractedWithEvent.Subscribe(Handler.OnBoutonSecret)

            # Connecter les boutons d'achat des boutiques
            for (Switch : Secret.SwitchAchatSecret):
                # on liste les joueurs
                for (Player : GetPlayspace().GetPlayers()):
                    if (Secret.TrackerSecret.GetValue(Player) >= 1):
                        Switch.SetState(Player, true)
                    else:
                        Switch.SetState(Player, false)
                
                # ! On connecte les événements après avoir mis à jour l'état des boutons pour éviter les triggers 
                Switch.TurnedOnEvent.Subscribe(Handler.OnSwitchOn)
                Switch.TurnedOffEvent.Subscribe(Handler.OnSwitchOff)

        # Ecouter les nouveaux joueurs pour charger leur persistance
        Playspace := GetPlayspace()
        Playspace.PlayerAddedEvent().Subscribe(OnJoueurRejoint)

        Print("Secret Equilibre - Pret !")

    # === CHARGEMENT POUR LES NOUVEAUX JOUEURS ===
    OnJoueurRejoint(Joueur : player) : void =
        for (Secret : Secrets):
            Secret.TrackerSecret.Load(Joueur)
            
        spawn { OnJoueurRejointSecond(Joueur) }
        Print("Secrets charges pour un nouveau joueur")
    
    OnJoueurRejointSecond(Joueur : player)<suspends> : void =
        Sleep(1.0)

        # ! On signale qu'on est entrain de modifier l'état des boutons d'achat pour éviter les triggers
        set ModificationEnCours = true
        for (Secret : Secrets):
            for (Switch : Secret.SwitchAchatSecret):
                if (Secret.TrackerSecret.GetValue(Joueur) >= 1):
                    Switch.SetState(Joueur, true)
                else:
                    Switch.SetState(Joueur, false)
        set ModificationEnCours = false

    ExecuteSecretSequence(Agent : agent,GranterSecret : item_granter_device,ConditionalCheck : conditional_button_device, Name : string) <suspends> : void =
        Success := GrantItemAndCheck(GranterSecret, Agent, ConditionalCheck)
        if (Success = true):
            HUDGlobal.Show(MsgSecretDecouvert(Name), ?DisplayTime := 5.0)
