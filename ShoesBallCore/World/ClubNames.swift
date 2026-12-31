import Foundation

/// What a club is named after: a trade, an animal, or a wind or piece of coast.
struct ClubIdentity: Hashable {
    var word: String
    /// The nickname supporters use, article included.
    var nickname: String
    /// Winds and places follow the town in the club name; trades and animals lead it in some languages.
    var isElement: Bool
}

/// Everything needed to name one league's clubs, stadiums and competitions. All of it is invented.
struct LeagueNaming {
    var leagueName: String
    var divisionNames: [String]
    var cupName: String
    var towns: [String]
    var identities: [ClubIdentity]
    var stadiums: [String]
    /// Builds the club name from the identity and the town.
    var compose: (ClubIdentity, String) -> String
}

enum ClubNames {
    static let continentalName = "Four Winds Cup"
    static let nationsCupName = "Meridian Cup"

    static func naming(forLeague league: Int) -> LeagueNaming {
        switch league {
        case 0: return tavoria
        case 1: return thornmere
        case 2: return hohenmark
        default: return montarea
        }
    }

    private static func list(_ text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func identities(trades: String, animals: String, elements: String,
                                   nickname: (String) -> String) -> [ClubIdentity] {
        var result: [ClubIdentity] = []
        for word in list(trades) + list(animals) {
            result.append(ClubIdentity(word: word.components(separatedBy: "|").last ?? word, nickname: nickname(word), isElement: false))
        }
        for word in list(elements) {
            result.append(ClubIdentity(word: word.components(separatedBy: "|").last ?? word, nickname: nickname(word), isElement: true))
        }
        return result
    }

    /// Entries are written "article|word" where the language needs an article for the nickname.
    private static func articled(_ entry: String) -> String {
        let parts = entry.components(separatedBy: "|")
        guard parts.count == 2 else { return entry }
        return parts[0].hasSuffix("'") ? parts[0] + parts[1] : parts[0] + " " + parts[1]
    }

    private static let tavoria = LeagueNaming(
        leagueName: "Liga Atlântida",
        divisionNames: ["Atlântida Ouro", "Atlântida Prata"],
        cupName: "Taça dos Ofícios",
        towns: list("""
            Alvadelo,Mourzedo,Ribafonte,Pedravia,Corvelha,Salgueda,Montezelo,Vilarmosto,Carvalhende,Fragadouro,Penalume,
            Torrealva,Azinheda,Marvanda,Lousamar,Castrovide,Barrocais,Freixomil,Seixalvo,Arcozende,Tojalva,Cabedeira,
            Urzelha,Lamiçal,Vargedo,Zambulha,Sobralva,Medronheda,Giestoso,Olmedal,Nevoalva,Quintarém
            """),
        identities: identities(
            trades: "Os|Ferreiros,Os|Tecelões,Os|Pescadores,Os|Oleiros,Os|Moleiros,Os|Salineiros,Os|Tanoeiros,Os|Canteiros,Os|Vidreiros,Os|Corticeiros,Os|Barqueiros,Os|Pastores,Os|Mineiros,Os|Faroleiros,Os|Cesteiros",
            animals: "Os|Lobos,As|Garças,Os|Javalis,Os|Linces,Os|Corvos,As|Lontras,As|Raposas,As|Cegonhas,Os|Texugos,Os|Milhafres",
            elements: "A|Nortada,O|Suão,A|Maré,O|Levante,A|Serrania,A|Ribeira,O|Estuário",
            nickname: articled),
        stadiums: list("""
            Estádio da Ribeira Velha,Campo do Moinho,Parque das Salinas,Estádio do Farol,Campo da Fraga,
            Estádio dos Castanheiros,Parque da Maré,Estádio do Cais Novo,Campo da Bigorna,Estádio do Tear,
            Parque das Oliveiras,Estádio do Vento Norte,Campo da Pedreira,Estádio do Alto da Serra,
            Estádio da Ponte Velha,Parque dos Pinheiros,Estádio da Lezíria,Campo do Estaleiro,Estádio da Forja,
            Parque das Marés Vivas,Campo do Chafariz,Estádio da Eira,Parque do Montado,Estádio das Fontes Frias,
            Campo da Barra,Estádio do Sobreiral,Parque da Atalaia,Estádio dos Loureiros,Campo do Açude,Estádio da Nora
            """),
        compose: { identity, town in
            identity.isElement ? "\(town) \(identity.word)" : "\(identity.word) de \(town)"
        })

    private static let thornmere = LeagueNaming(
        leagueName: "Thornmere League",
        divisionNames: ["Crown Division", "Shield Division"],
        cupName: "Guilds Cup",
        towns: list("""
            Brackenholt,Coldmere,Dunnerby,Eldergate,Fenhollow,Gorsewick,Hallowmoor,Kestrelby,Marlstead,Osterhaven,
            Pennygarth,Quillmouth,Rookholt,Stanmere,Thistlecombe,Wexbourne,Yarrowby,Mirewater,Oakenhythe,Saltmarrow,
            Tarnbeck,Underlow,Wickenfell,Harrowgale,Lowstrand,Cindermouth,Brinewell,Emberley,Foxhallow,Greywether,
            Nettlethorpe,Ashenford
            """),
        identities: identities(
            trades: "Coopers,Wheelwrights,Chandlers,Fletchers,Tanners,Weavers,Masons,Thatchers,Ropemakers,Glaziers,Saltmen,Shipwrights,Cutlers,Drovers,Quarrymen",
            animals: "Otters,Herons,Badgers,Kestrels,Stoats,Hares,Gannets,Martens,Curlews,Pikes",
            elements: "Gale,Northwind,Tide,Marsh,Moor,Headland,Squall",
            nickname: { "The \($0)" }),
        stadiums: list("""
            The Ropewalk,Tannery Lane,Millrace Park,Saltings Ground,Gale Road,The Anvil,Kiln Field,Heron Meadow,
            Quarry End,Lantern Park,Tidewater Ground,The Cooperage,Windrow Park,Foundry Fields,Harbour Reach,The Loom,
            Chandlers Yard,Bracken Bank,Otter Bridge,Stoneboat Park,The Wharf,Lime Kiln Road,Northwind Stadium,
            Thatch End,Cinder Lane,Wheelhouse Park,Greywater Ground,The Holloway,Beacon Field,Drovers Way
            """),
        compose: { identity, town in "\(town) \(identity.word)" })

    private static let hohenmark = LeagueNaming(
        leagueName: "Hohenmark-Liga",
        divisionNames: ["Oberklasse", "Unterklasse"],
        cupName: "Zunftpokal",
        towns: list("""
            Grauweil,Tannbruck,Falkenried,Sturmhagen,Nebelbach,Kupferode,Wolfsgrund,Eisfelden,Rabenstedt,Hohlenau,
            Birkenfurt,Dachsweiler,Erlenmoor,Finsterthal,Glockenried,Hirschlingen,Kesselborn,Lindwangen,Moosbrück,
            Nordhafen,Ostermühl,Quellingen,Rosswede,Silberach,Torfheim,Uhlenbrook,Weidenkamm,Zinnberg,Ambossen,
            Brunnstadt,Salzhuben,Steinwarde
            """),
        identities: identities(
            trades: "Schmiede,Köhler,Flößer,Glasbläser,Weber,Gerber,Böttcher,Steinmetze,Fischer,Bergleute,Salzsieder,Seiler,Zimmerer,Schiffer,Kupferstecher",
            animals: "Falken,Dachse,Luchse,Otter,Reiher,Hirsche,Raben,Keiler,Biber,Marder",
            elements: "Nordwind,Föhn,Brandung,Nebel,Gischt,Moor,Küste",
            nickname: { "Die \($0)" }),
        stadiums: list("""
            Stadion am Mühlbach,Schmiedepark,Arena an der Saline,Nordwindstadion,Kupferhof-Stadion,Stadion am Hafen,
            Waldkampfbahn,Glashütten-Arena,Stadion an der Alten Brücke,Weberwiese,Falkenhorst,Steinbruchstadion,
            Stadion am Leuchtturm,Köhlergrund,Lindenkampfbahn,Stadion an der Furt,Gerberau-Park,Flößerwiese,
            Nebeltal-Arena,Stadion am Wehr,Zunfthaus-Arena,Moorstadion,Hirschgraben,Stadion Dreieichen,Seilerbahn,
            Ambossarena,Torfstich-Stadion,Brandungsarena,Bergmannsfeld,Silberkamm-Stadion
            """),
        compose: { identity, town in "\(identity.word) \(town)" })

    private static let montarea = LeagueNaming(
        leagueName: "Lega Montarea",
        divisionNames: ["Girone d'Oro", "Girone d'Argento"],
        cupName: "Coppa delle Arti",
        towns: list("""
            Castelbruno,Roccavalmira,Pontelisso,Fiumarolo,Montesalice,Torrevento,Borgofosco,Valdarco,Pietrachiara,
            Sassoleto,Collemirto,Acquarena,Campotasso,Monteverro,Rivascura,Selvanera,Vignalto,Lagobruno,Fontelupo,
            Costaferra,Nocereto,Ulivara,Zaffirano,Brezzano,Dossoforte,Erbaluna,Gineprale,Isolabianca,Querciola,
            Tufarello,Marecchiara,Cervalto
            """),
        identities: identities(
            trades: "I|Fabbri,I|Tessitori,I|Pescatori,I|Vetrai,I|Bottai,I|Mugnai,Gli|Scalpellini,I|Cordai,I|Carbonai,I|Barcaioli,I|Salinari,I|Vasai,I|Conciatori,I|Minatori,I|Pastori",
            animals: "I|Lupi,Gli|Aironi,I|Cinghiali,I|Falchi,Le|Lontre,Le|Volpi,I|Tassi,I|Corvi,Le|Linci,I|Gabbiani",
            elements: "La|Tramontana,Il|Libeccio,Il|Maestrale,Lo|Scirocco,Il|Grecale,La|Mareggiata,La|Scogliera",
            nickname: articled),
        stadiums: list("""
            Stadio del Mulino,Campo dei Tessitori,Stadio della Tramontana,Arena delle Saline,Stadio del Faro,
            Campo della Fornace,Stadio dei Cipressi,Stadio del Ponte Antico,Arena del Maestrale,Stadio della Cava,
            Campo degli Ulivi,Stadio del Molo,Stadio delle Vigne,Arena dell'Incudine,Stadio della Darsena,
            Campo del Telaio,Stadio dei Castagni,Stadio della Rocca,Arena del Libeccio,Stadio dell'Argine,
            Campo delle Fonti,Stadio del Borgo,Stadio della Torre,Arena dei Pini,Stadio del Vetro,Campo della Macina,
            Stadio delle Ginestre,Stadio del Carbone,Arena della Marina,Stadio dei Gelsi
            """),
        compose: { identity, town in
            identity.isElement ? "\(town) \(identity.word)" : "\(identity.word) \(town)"
        })
}
