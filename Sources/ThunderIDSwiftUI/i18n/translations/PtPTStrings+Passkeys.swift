// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

extension PtPTStrings {
    /// The pt-PT strings of the passkey components.
    static let passkeys: [String: String] = [
        "user.passkeys.heading": "Chaves de acesso",
        "user.passkeys.description":
            "Inicie sessão com a impressão digital, o rosto ou o bloqueio de ecrã em vez de uma palavra-passe.",
        "user.passkeys.empty": "Ainda não adicionou nenhuma chave de acesso.",
        "user.passkeys.unnamed": "Chave de acesso",
        "user.passkeys.add": "Adicionar uma chave de acesso",
        "user.passkeys.add.name.label": "Nome",
        "user.passkeys.add.name.placeholder": "Por exemplo, Portátil do trabalho",
        "user.passkeys.add.intro.description":
            "Ser-lhe-á pedido que desbloqueie este dispositivo com a sua impressão digital, rosto ou bloqueio de " +
            "ecrã. A chave de acesso é guardada neste dispositivo ou no seu gestor de palavras-passe.",
        "user.passkeys.add.intro.no_password": "Nenhuma palavra-passe para memorizar ou escrever",
        "user.passkeys.add.intro.phishing": "Funciona apenas neste site, por isso não pode ser alvo de phishing",
        "user.passkeys.add.waiting.heading": "A aguardar o seu dispositivo",
        "user.passkeys.add.waiting.description": "Siga as instruções para confirmar que é você.",
        "user.passkeys.add.created.heading": "Chave de acesso criada",
        "user.passkeys.add.created.description": "Dê-lhe um nome para distinguir as suas chaves de acesso.",
        "user.passkeys.add.skip": "Ignorar",
        "user.passkeys.add.save": "Guardar",
        "user.passkeys.add.continue": "Continuar",
        "user.passkeys.cancel": "Cancelar",
        "user.passkeys.add.success": "Chave de acesso adicionada.",
        "user.passkeys.remove": "Remover",
        "user.passkeys.remove.confirm.heading": "Remover chave de acesso",
        "user.passkeys.remove.confirm.description": "Deixará de poder iniciar sessão com {name}.",
        "user.passkeys.remove.confirm.last":
            "Esta é a sua última chave de acesso. Precisará de outra forma de iniciar sessão, como a sua " +
            "palavra-passe.",
        "user.passkeys.remove.success": "Chave de acesso removida.",
        "user.passkeys.error.load": "Não foi possível carregar as suas chaves de acesso. Tente novamente.",
        "user.passkeys.error.add": "Não foi possível adicionar a chave de acesso. Tente novamente.",
        "user.passkeys.error.remove": "Não foi possível remover a chave de acesso. Tente novamente.",
        "user.passkeys.error.cancelled": "A adição da chave de acesso foi cancelada ou expirou.",
        "user.passkeys.error.already_registered": "Este dispositivo já tem uma chave de acesso para a sua conta.",
        "user.passkeys.error.unsupported": "Este dispositivo não suporta chaves de acesso.",
        "user.passkeys.error.name_too_long": "Utilize um nome com 64 caracteres ou menos.",
        "user.passkeys.error.delegated":
            "As chaves de acesso não podem ser alteradas ao agir em nome de outro utilizador.",
        "user.passkeys.error.relying_party":
            "Não é possível adicionar chaves de acesso neste domínio. Contacte o seu administrador.",
        "user.passkeys.error.forbidden":
            "A sua conta não pode alterar as chaves de acesso neste momento. Contacte o seu administrador.",
        "user.passkeys.error.not_found": "Esta chave de acesso já não existe."
    ]
}
