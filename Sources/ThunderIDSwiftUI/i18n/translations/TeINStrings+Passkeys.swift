// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

extension TeINStrings {
    /// The te-IN strings of the passkey components.
    static let passkeys: [String: String] = [
        "user.passkeys.heading": "పాస్\u{200C}కీలు",
        "user.passkeys.description":
            "పాస్\u{200C}వర్డ్\u{200C}కు బదులుగా మీ వేలిముద్ర, ముఖం లేదా స్క్రీన్ లాక్\u{200C}తో సైన్ ఇన్ చేయండి.",
        "user.passkeys.empty": "మీరు ఇంకా ఏ పాస్\u{200C}కీని జోడించలేదు.",
        "user.passkeys.unnamed": "పాస్\u{200C}కీ",
        "user.passkeys.add": "పాస్\u{200C}కీని జోడించండి",
        "user.passkeys.add.name.label": "పేరు",
        "user.passkeys.add.name.placeholder": "ఉదాహరణకు, ఆఫీస్ ల్యాప్\u{200C}టాప్",
        "user.passkeys.add.intro.description":
            "మీ వేలిముద్ర, ముఖం లేదా స్క్రీన్ లాక్\u{200C}తో ఈ పరికరాన్ని అన్\u{200C}లాక్ చేయమని మిమ్మల్ని " +
            "అడుగుతారు. పాస్\u{200C}కీ ఈ పరికరంలో లేదా మీ పాస్\u{200C}వర్డ్ మేనేజర్\u{200C}లో సేవ్ అవుతుంది.",
        "user.passkeys.add.intro.no_password": "గుర్తుంచుకోవడానికి లేదా టైప్ చేయడానికి పాస్\u{200C}వర్డ్ అవసరం లేదు",
        "user.passkeys.add.intro.phishing": "ఈ సైట్\u{200C}లో మాత్రమే పనిచేస్తుంది, కాబట్టి దీన్ని ఫిషింగ్ చేయలేరు",
        "user.passkeys.add.waiting.heading": "మీ పరికరం కోసం వేచి ఉంది",
        "user.passkeys.add.waiting.description": "మీరేనని ధృవీకరించడానికి సూచనలను అనుసరించండి.",
        "user.passkeys.add.created.heading": "పాస్\u{200C}కీ సృష్టించబడింది",
        "user.passkeys.add.created.description": "మీ పాస్\u{200C}కీలను వేరుగా గుర్తించడానికి దీనికి ఒక పేరు ఇవ్వండి.",
        "user.passkeys.add.skip": "దాటవేయి",
        "user.passkeys.add.save": "సేవ్ చేయి",
        "user.passkeys.add.continue": "కొనసాగించండి",
        "user.passkeys.cancel": "రద్దు చేయండి",
        "user.passkeys.add.success": "పాస్\u{200C}కీ జోడించబడింది.",
        "user.passkeys.remove": "తీసివేయండి",
        "user.passkeys.remove.confirm.heading": "పాస్\u{200C}కీని తీసివేయండి",
        "user.passkeys.remove.confirm.description": "మీరు ఇకపై {name}తో సైన్ ఇన్ చేయలేరు.",
        "user.passkeys.remove.confirm.last":
            "ఇది మీ చివరి పాస్\u{200C}కీ. సైన్ ఇన్ చేయడానికి మీ పాస్\u{200C}వర్డ్ వంటి మరో మార్గం అవసరం.",
        "user.passkeys.remove.success": "పాస్\u{200C}కీ తీసివేయబడింది.",
        "user.passkeys.error.load": "మీ పాస్\u{200C}కీలను లోడ్ చేయలేకపోయాం. దయచేసి మళ్లీ ప్రయత్నించండి.",
        "user.passkeys.error.add": "పాస్\u{200C}కీని జోడించలేకపోయాం. దయచేసి మళ్లీ ప్రయత్నించండి.",
        "user.passkeys.error.remove": "పాస్\u{200C}కీని తీసివేయలేకపోయాం. దయచేసి మళ్లీ ప్రయత్నించండి.",
        "user.passkeys.error.cancelled": "పాస్\u{200C}కీ జోడించడం రద్దు చేయబడింది లేదా సమయం ముగిసింది.",
        "user.passkeys.error.already_registered": "ఈ పరికరంలో మీ ఖాతాకు ఇప్పటికే ఒక పాస్\u{200C}కీ ఉంది.",
        "user.passkeys.error.unsupported": "ఈ పరికరం పాస్\u{200C}కీలకు మద్దతు ఇవ్వదు.",
        "user.passkeys.error.name_too_long": "64 లేదా అంతకంటే తక్కువ అక్షరాల పేరును ఉపయోగించండి.",
        "user.passkeys.error.delegated": "మరొక వినియోగదారు తరపున పని చేస్తున్నప్పుడు పాస్\u{200C}కీలను మార్చలేరు.",
        "user.passkeys.error.relying_party":
            "ఈ డొమైన్\u{200C}లో పాస్\u{200C}కీలను జోడించలేరు. దయచేసి మీ నిర్వాహకుడిని సంప్రదించండి.",
        "user.passkeys.error.forbidden":
            "మీ ఖాతా ప్రస్తుతం దాని పాస్\u{200C}కీలను మార్చలేదు. దయచేసి మీ నిర్వాహకుడిని సంప్రదించండి.",
        "user.passkeys.error.not_found": "ఈ పాస్\u{200C}కీ ఇప్పుడు లేదు."
    ]
}
