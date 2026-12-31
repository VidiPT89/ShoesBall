import Foundation

/// Linguistic family a nation draws its names from.
enum NameFlavour: String, Codable, CaseIterable {
    case lusitan, iberic, italic, germanic, nordic, slavic, anglo, gallic
}

struct Nation: Codable, Identifiable, Hashable {
    var id: Int
    var name: String
    var adjective: String
    /// Three-letter code for scoreboards.
    var code: String
    /// Two or three colours, drawn according to `flagLayout`.
    var flagColours: [RGB]
    /// 0 horizontal bands, 1 vertical bands, 2 cross, 3 diagonal, 4 hoist triangle, 5 centred disc.
    var flagLayout: Int
    var flavour: NameFlavour
    /// Second family mixed into the name pool, so that nations sharing a flavour do not sound alike.
    var secondFlavour: NameFlavour?
    /// Index of the league this nation hosts, or -1.
    var league: Int

    static let flagLayoutCount = 6

    init(id: Int, name: String, adjective: String, code: String, flagColours: [RGB], flagLayout: Int,
         flavour: NameFlavour, secondFlavour: NameFlavour? = nil, league: Int = -1) {
        self.id = id
        self.name = name
        self.adjective = adjective
        self.code = code
        self.flagColours = flagColours
        self.flagLayout = flagLayout
        self.flavour = flavour
        self.secondFlavour = secondFlavour
        self.league = league
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        adjective = try c.decodeIfPresent(String.self, forKey: .adjective) ?? ""
        code = try c.decodeIfPresent(String.self, forKey: .code) ?? ""
        flagColours = try c.decodeIfPresent([RGB].self, forKey: .flagColours) ?? [RGB(0xF7F3EA), RGB(0x0A0A0F)]
        flagLayout = try c.decodeIfPresent(Int.self, forKey: .flagLayout) ?? 0
        flavour = try c.decodeIfPresent(NameFlavour.self, forKey: .flavour) ?? .anglo
        secondFlavour = try c.decodeIfPresent(NameFlavour.self, forKey: .secondFlavour)
        league = try c.decodeIfPresent(Int.self, forKey: .league) ?? -1
    }

    var firstNames: [String] {
        NamePools.firstNames(flavour) + (secondFlavour.map { NamePools.firstNames($0) } ?? [])
    }

    var surnames: [String] {
        NamePools.surnames(flavour) + (secondFlavour.map { NamePools.surnames($0) } ?? [])
    }
}

enum Nations {
    static let count = 16

    /// The first four host the leagues, in league order.
    static let all: [Nation] = [
        Nation(id: 0, name: "Tavória", adjective: "Tavorian", code: "TAV",
               flagColours: [RGB(0x0F766E), RGB(0xF7F3EA), RGB(0xDD7400)], flagLayout: 1, flavour: .lusitan, league: 0),
        Nation(id: 1, name: "Thornmere", adjective: "Thornmerian", code: "THO",
               flagColours: [RGB(0x1E3A8A), RGB(0xF7F3EA), RGB(0xB91C1C)], flagLayout: 2, flavour: .anglo, league: 1),
        Nation(id: 2, name: "Hohenmark", adjective: "Hohenmarker", code: "HOH",
               flagColours: [RGB(0x0A0A0F), RGB(0xFCBB00), RGB(0xF7F3EA)], flagLayout: 0, flavour: .germanic, league: 2),
        Nation(id: 3, name: "Montarea", adjective: "Montarean", code: "MON",
               flagColours: [RGB(0x15803D), RGB(0xF7F3EA), RGB(0x1D4ED8)], flagLayout: 1, flavour: .italic, league: 3),
        Nation(id: 4, name: "Soledana", adjective: "Soledanan", code: "SOL",
               flagColours: [RGB(0xB91C1C), RGB(0xFCBB00)], flagLayout: 0, flavour: .iberic),
        Nation(id: 5, name: "Aurelande", adjective: "Aurelandic", code: "AUR",
               flagColours: [RGB(0x1D4ED8), RGB(0xFCBB00), RGB(0xF7F3EA)], flagLayout: 3, flavour: .gallic),
        Nation(id: 6, name: "Fjellmark", adjective: "Fjellmarker", code: "FJE",
               flagColours: [RGB(0xF7F3EA), RGB(0x0EA5E9), RGB(0x1E3A8A)], flagLayout: 2, flavour: .nordic),
        Nation(id: 7, name: "Zarovia", adjective: "Zarovian", code: "ZAR",
               flagColours: [RGB(0x7C2D12), RGB(0xF7F3EA), RGB(0x0A0A0F)], flagLayout: 0, flavour: .slavic),
        Nation(id: 8, name: "Maravel", adjective: "Maravelian", code: "MAR",
               flagColours: [RGB(0x0EA5E9), RGB(0xFCBB00)], flagLayout: 5, flavour: .lusitan, secondFlavour: .iberic),
        Nation(id: 9, name: "Eldermoor", adjective: "Eldermoorish", code: "ELD",
               flagColours: [RGB(0x365314), RGB(0xF7F3EA), RGB(0xDD7400)], flagLayout: 4, flavour: .anglo, secondFlavour: .nordic),
        Nation(id: 10, name: "Brennland", adjective: "Brennlander", code: "BRE",
               flagColours: [RGB(0xB91C1C), RGB(0xF7F3EA)], flagLayout: 1, flavour: .germanic, secondFlavour: .nordic),
        Nation(id: 11, name: "Valcerra", adjective: "Valcerran", code: "VAL",
               flagColours: [RGB(0x6D28D9), RGB(0xFCBB00), RGB(0xF7F3EA)], flagLayout: 4, flavour: .italic, secondFlavour: .iberic),
        Nation(id: 12, name: "Cantarena", adjective: "Cantarenan", code: "CAN",
               flagColours: [RGB(0xFCBB00), RGB(0x15803D), RGB(0xB91C1C)], flagLayout: 3, flavour: .iberic, secondFlavour: .lusitan),
        Nation(id: 13, name: "Lysanne", adjective: "Lysannois", code: "LYS",
               flagColours: [RGB(0xF7F3EA), RGB(0x6D28D9)], flagLayout: 5, flavour: .gallic, secondFlavour: .italic),
        Nation(id: 14, name: "Skarheim", adjective: "Skarheimer", code: "SKA",
               flagColours: [RGB(0x0A0A0F), RGB(0x0EA5E9), RGB(0xF7F3EA)], flagLayout: 2, flavour: .nordic, secondFlavour: .germanic),
        Nation(id: 15, name: "Dravenka", adjective: "Dravenkan", code: "DRA",
               flagColours: [RGB(0x15803D), RGB(0xFCBB00), RGB(0x0A0A0F)], flagLayout: 0, flavour: .slavic, secondFlavour: .germanic),
    ]
}

/// Common given names and surnames per flavour. They are everyday names on purpose:
/// what must never appear is a famous pairing, and `NameBlocklist` guards that.
enum NamePools {
    static func firstNames(_ flavour: NameFlavour) -> [String] {
        switch flavour {
        case .lusitan: return lusitanFirst
        case .iberic: return ibericFirst
        case .italic: return italicFirst
        case .germanic: return germanicFirst
        case .nordic: return nordicFirst
        case .slavic: return slavicFirst
        case .anglo: return angloFirst
        case .gallic: return gallicFirst
        }
    }

    static func surnames(_ flavour: NameFlavour) -> [String] {
        switch flavour {
        case .lusitan: return lusitanLast
        case .iberic: return ibericLast
        case .italic: return italicLast
        case .germanic: return germanicLast
        case .nordic: return nordicLast
        case .slavic: return slavicLast
        case .anglo: return angloLast
        case .gallic: return gallicLast
        }
    }

    private static func list(_ text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static let lusitanFirst = list("""
        Afonso,André,António,Artur,Bernardo,Bruno,Caetano,Carlos,Daniel,David,Dinis,Diogo,Duarte,Eduardo,Fábio,Filipe,
        Francisco,Gabriel,Gaspar,Gil,Gonçalo,Guilherme,Gustavo,Henrique,Hugo,Ivo,Jaime,João,Joaquim,Jorge,José,Leandro,
        Leonel,Lourenço,Luís,Manuel,Marco,Martim,Mateus,Miguel,Nelson,Nuno,Óscar,Paulo,Pedro,Rafael,Raul,Renato,Ricardo,
        Rodrigo,Rúben,Rui,Salvador,Samuel,Sérgio,Simão,Tiago,Tomás,Valter,Vasco,Vicente,Vítor,Xavier,Zeferino
        """)

    private static let lusitanLast = list("""
        Abrantes,Almeida,Alves,Amaral,Andrade,Antunes,Araújo,Azevedo,Baptista,Barbosa,Barros,Bastos,Borges,Branco,Brandão,
        Brito,Cabral,Caldeira,Campos,Cardoso,Carneiro,Carvalho,Castro,Coelho,Cordeiro,Correia,Costa,Coutinho,Cruz,Cunha,
        Dias,Domingues,Duarte,Esteves,Faria,Fernandes,Ferreira,Figueiredo,Fonseca,Freitas,Garcia,Gaspar,Gomes,Gonçalves,
        Guerreiro,Guimarães,Henriques,Jesus,Leite,Lopes,Loureiro,Macedo,Machado,Magalhães,Marques,Martins,Matos,Melo,
        Mendes,Miranda,Monteiro,Morais,Moreira,Mota,Moura,Nascimento,Neves,Nogueira,Nunes,Oliveira,Pacheco,Paiva,Pereira,
        Pinheiro,Pinto,Pires,Queirós,Ramos,Rebelo,Reis,Ribeiro,Rocha,Rodrigues,Sá,Salgado,Santos,Sequeira,Silva,Simões,
        Soares,Sousa,Tavares,Teixeira,Torres,Valente,Vaz,Vieira,Xavier
        """)

    private static let ibericFirst = list("""
        Adrián,Alberto,Alejandro,Álvaro,Andrés,Ángel,Antonio,Arturo,Benito,Carlos,César,Cristian,Daniel,Diego,Domingo,
        Eduardo,Emilio,Enrique,Esteban,Fabián,Felipe,Fernando,Francisco,Gabriel,Gonzalo,Guillermo,Héctor,Hugo,Ignacio,
        Iker,Iván,Jaime,Javier,Jesús,Joaquín,Jorge,José,Juan,Julián,Lorenzo,Lucas,Luis,Manuel,Marcos,Mario,Martín,Mateo,
        Miguel,Nicolás,Óscar,Pablo,Pedro,Rafael,Ramón,Raúl,Ricardo,Roberto,Rodrigo,Rubén,Salvador,Santiago,Sergio,Tomás,
        Víctor,Vicente
        """)

    private static let ibericLast = list("""
        Aguilar,Alonso,Álvarez,Arias,Benítez,Blanco,Bravo,Caballero,Cabrera,Calvo,Campos,Cano,Carmona,Carrasco,Castillo,
        Castro,Cortés,Crespo,Cruz,Delgado,Díaz,Diez,Domínguez,Durán,Escobar,Espinosa,Esteban,Fernández,Ferrer,Flores,
        Fuentes,Gallego,García,Garrido,Gil,Giménez,Gómez,González,Guerrero,Gutiérrez,Hernández,Herrera,Herrero,Hidalgo,
        Ibáñez,Iglesias,Jiménez,León,López,Lorenzo,Lozano,Marín,Márquez,Martínez,Medina,Méndez,Molina,Montero,Mora,
        Morales,Moreno,Muñoz,Navarro,Nieto,Núñez,Ortega,Ortiz,Parra,Pascual,Pastor,Peña,Pérez,Prieto,Ramírez,Ramos,Rey,
        Reyes,Rivera,Rodríguez,Rojas,Romero,Rubio,Ruiz,Sáez,Sánchez,Santana,Santiago,Sanz,Serrano,Soler,Soto,Suárez,
        Torres,Vargas,Vázquez,Vega,Velasco,Vidal
        """)

    private static let italicFirst = list("""
        Alberto,Aldo,Alessandro,Alessio,Andrea,Angelo,Antonio,Carlo,Cesare,Claudio,Cristiano,Daniele,Dario,Davide,
        Domenico,Edoardo,Elia,Emanuele,Enrico,Ettore,Fabio,Federico,Filippo,Francesco,Gabriele,Giacomo,Gianluca,Giorgio,
        Giovanni,Giulio,Giuseppe,Guido,Jacopo,Leonardo,Lorenzo,Luca,Luigi,Manuel,Marco,Mario,Massimo,Matteo,Mattia,
        Michele,Nicola,Nicolò,Paolo,Pietro,Raffaele,Renato,Riccardo,Roberto,Salvatore,Samuele,Sergio,Silvio,Simone,
        Stefano,Tommaso,Umberto,Valerio,Vincenzo,Vittorio,Walter
        """)

    private static let italicLast = list("""
        Amato,Barbieri,Barone,Basile,Battaglia,Bellini,Benedetti,Bernardi,Bianchi,Bianco,Bruno,Caputo,Carbone,Caruso,
        Cattaneo,Colombo,Conte,Conti,Coppola,Costa,D'Amico,D'Angelo,De Angelis,De Luca,De Rosa,De Santis,Donati,Esposito,
        Fabbri,Farina,Ferrara,Ferrari,Ferraro,Ferri,Fiore,Fontana,Galli,Gallo,Gatti,Gentile,Giordano,Giuliani,Grasso,
        Greco,Guerra,Leone,Lombardi,Lombardo,Longo,Mancini,Marchetti,Mariani,Marini,Marino,Martinelli,Martini,Mazza,
        Messina,Montanari,Monti,Morelli,Moretti,Negri,Neri,Orlando,Pagano,Palumbo,Parisi,Pellegrini,Pellegrino,Piras,
        Rinaldi,Riva,Rizzi,Rizzo,Romano,Rossetti,Rossi,Ruggiero,Russo,Sala,Salvi,Sanna,Santoro,Sartori,Serra,Silvestri,
        Sorrentino,Testa,Valentini,Villa,Vitale,Vitali,Volpe,Zanella,Zanetti
        """)

    private static let germanicFirst = list("""
        Achim,Alexander,Andreas,Anton,Benedikt,Benjamin,Bernd,Christian,Christoph,Daniel,David,Dennis,Dominik,Elias,
        Emil,Erik,Fabian,Felix,Florian,Frank,Friedrich,Georg,Hannes,Hans,Heiko,Jakob,Jan,Jannik,Johannes,Jonas,Julian,
        Karl,Kevin,Klaus,Konrad,Lars,Leon,Lukas,Manuel,Marcel,Markus,Martin,Matthias,Max,Michael,Moritz,Niklas,Nico,
        Oliver,Oskar,Patrick,Paul,Peter,Philipp,Rainer,Robin,Sebastian,Simon,Stefan,Sven,Thomas,Tim,Tobias,Uwe,Valentin,
        Wolfgang
        """)

    private static let germanicLast = list("""
        Albrecht,Arnold,Bauer,Baumann,Beck,Becker,Berger,Bergmann,Böhm,Brandt,Braun,Busch,Dietrich,Engel,Ernst,Fischer,
        Frank,Franke,Friedrich,Fuchs,Graf,Groß,Günther,Haas,Hahn,Hartmann,Heinrich,Herrmann,Hoffmann,Hofmann,Horn,Huber,
        Jäger,Jung,Kaiser,Keller,Klein,Koch,Köhler,König,Kraus,Krause,Krüger,Kuhn,Kühn,Lang,Lange,Lehmann,Lorenz,Ludwig,
        Maier,Martin,Mayer,Meier,Meyer,Möller,Müller,Neumann,Otto,Peters,Pfeiffer,Pohl,Richter,Roth,Sauer,Schäfer,
        Schmid,Schmidt,Schmitt,Schmitz,Schneider,Scholz,Schreiber,Schröder,Schubert,Schulte,Schulz,Schulze,Schumacher,
        Schuster,Schwarz,Seidel,Simon,Sommer,Stein,Thomas,Vogel,Vogt,Voigt,Wagner,Walter,Weber,Weiß,Werner,Winkler,
        Winter,Wolf,Wolff,Ziegler,Zimmermann
        """)

    private static let nordicFirst = list("""
        Aksel,Anders,Andreas,Anton,Arvid,Axel,Birger,Bjørn,Christian,Daniel,Edvin,Einar,Eirik,Elias,Emil,Erik,Erling,
        Espen,Filip,Fredrik,Gustav,Håkon,Henrik,Isak,Jakob,Jens,Joakim,Johan,Jonas,Jørgen,Kasper,Kristian,Lars,Leif,
        Linus,Magnus,Marius,Markus,Martin,Mathias,Mikkel,Morten,Nils,Ola,Olav,Ole,Oscar,Oskar,Petter,Rasmus,Rune,Sander,
        Sebastian,Sigurd,Simon,Sindre,Stian,Sven,Tobias,Tor,Trond,Truls,Vegard,Viktor
        """)

    private static let nordicLast = list("""
        Aas,Andersen,Andersson,Andreassen,Antonsen,Arnesen,Bakke,Bakken,Berg,Berge,Bergström,Berntsen,Birkeland,Björk,
        Borg,Carlsen,Christensen,Dahl,Dalen,Danielsen,Edvardsen,Eide,Ek,Eliassen,Engen,Eriksen,Eriksson,Forsberg,
        Fredriksen,Gundersen,Gustafsson,Hagen,Halvorsen,Hansen,Hansson,Hauge,Haugen,Helland,Henriksen,Holm,Holmberg,
        Isaksen,Iversen,Jakobsen,Jensen,Johansen,Johansson,Johnsen,Jonsson,Karlsen,Karlsson,Knudsen,Knutsen,Kristiansen,
        Kristoffersen,Larsen,Larsson,Lie,Lien,Lind,Lindberg,Lindgren,Lindqvist,Lund,Lundberg,Madsen,Magnusson,Mathisen,
        Mikkelsen,Moe,Moen,Myhre,Nielsen,Nilsen,Nilsson,Nygård,Olsen,Olsson,Paulsen,Pedersen,Persson,Pettersen,Rasmussen,
        Ruud,Sandberg,Sandvik,Simonsen,Sjöberg,Solberg,Solheim,Sørensen,Strand,Svendsen,Tangen,Thomassen,Tveit,Vik,
        Wikström
        """)

    private static let slavicFirst = list("""
        Adam,Aleksandar,Aleksei,Andrei,Anton,Bogdan,Boris,Borna,Dalibor,Damir,Danilo,Darko,Davor,Denis,Dmitri,Dominik,
        Dragan,Dušan,Emil,Filip,Goran,Grigor,Igor,Ilija,Ivan,Jakub,Jan,Josip,Kamil,Karel,Krzysztof,Lazar,Luka,Lukáš,
        Marek,Marko,Matej,Mateusz,Michal,Mikhail,Milan,Miloš,Miroslav,Nemanja,Nikola,Oleg,Ondřej,Pavel,Petar,Piotr,
        Radek,Roman,Sergei,Stanislav,Stefan,Tomáš,Tomasz,Vadim,Viktor,Vladimir,Vojtěch,Wojciech,Yuri,Zdeněk,Zoran
        """)

    private static let slavicLast = list("""
        Adamek,Antonov,Babić,Bartoš,Bednář,Beneš,Blažek,Bogdanov,Božić,Čermák,Černý,Doležal,Dvořák,Fedorov,Fiala,Hájek,
        Holub,Horák,Horvat,Hruška,Ivanov,Jankowski,Jelínek,Jovanović,Jurić,Kaczmarek,Kadlec,Kamiński,Knežević,Kolář,
        Kopecký,Kos,Kovač,Kovačević,Kowalczyk,Kowalski,Kozák,Kozłowski,Král,Krejčí,Kříž,Kučera,Kuznetsov,Lebedev,Lukić,
        Malý,Marek,Marković,Matić,Mazur,Mikulić,Morozov,Navrátil,Němec,Nikolić,Novák,Novotný,Nowak,Orlov,Pavlov,
        Pavlović,Pešek,Petrov,Petrović,Polák,Popov,Popović,Pospíšil,Procházka,Radić,Růžička,Sedláček,Šimek,Smirnov,
        Sokolov,Soukup,Stojanović,Svoboda,Sýkora,Szymański,Tomić,Urban,Vacek,Vasilev,Vávra,Veselý,Volkov,Vuković,
        Wiśniewski,Wójcik,Zajíc,Žák,Zelenka,Zeman,Zieliński,Zima,Živković
        """)

    private static let angloFirst = list("""
        Aaron,Adam,Alfie,Andrew,Arthur,Ben,Bradley,Callum,Charlie,Connor,Craig,Daniel,Darren,Dean,Declan,Dylan,Edward,
        Elliot,Ethan,Finley,Fraser,George,Graham,Harry,Harvey,Henry,Isaac,Jack,Jacob,James,Jamie,Joe,Joel,John,Jordan,
        Joseph,Josh,Kieran,Kyle,Lewis,Liam,Luke,Marcus,Mark,Matthew,Michael,Nathan,Oliver,Owen,Patrick,Paul,Reece,Rhys,
        Robert,Ross,Ryan,Sam,Scott,Sean,Stephen,Stuart,Thomas,Toby,Tyler,William,Zak
        """)

    private static let angloLast = list("""
        Adams,Allen,Anderson,Bailey,Baker,Barker,Barnes,Bell,Bennett,Booth,Bradley,Brooks,Brown,Butler,Campbell,Carter,
        Chapman,Clark,Clarke,Cole,Collins,Cook,Cooper,Cox,Davies,Dawson,Dixon,Edwards,Ellis,Evans,Fisher,Fletcher,Foster,
        Fox,Gibson,Graham,Gray,Green,Griffiths,Hall,Harris,Harrison,Hart,Harvey,Hill,Holmes,Howard,Hughes,Hunt,Jackson,
        James,Jenkins,Johnson,Jones,Kelly,Kennedy,King,Knight,Lee,Lewis,Lloyd,Marshall,Mason,Matthews,Mills,Mitchell,
        Moore,Morgan,Morris,Murphy,Murray,Palmer,Parker,Pearce,Phillips,Powell,Price,Reid,Richards,Roberts,Robinson,
        Rogers,Russell,Scott,Shaw,Simpson,Smith,Spencer,Stevens,Stewart,Taylor,Thompson,Turner,Walker,Ward,Watson,Webb,
        White,Wilkinson,Williams,Wilson,Wood,Wright,Young
        """)

    private static let gallicFirst = list("""
        Adrien,Alexandre,Antoine,Arnaud,Arthur,Aurélien,Baptiste,Bastien,Benoît,Cédric,Clément,Corentin,Damien,Denis,
        Didier,Dorian,Édouard,Émile,Étienne,Fabien,Florent,François,Gaël,Gaspard,Gauthier,Grégoire,Guillaume,Henri,Hugo,
        Jérémie,Jérôme,Jules,Julien,Laurent,Léo,Loïc,Louis,Luc,Lucas,Mathieu,Mathis,Maxime,Nathan,Nicolas,Noé,Olivier,
        Pascal,Paul,Pierre,Quentin,Raphaël,Rémi,Romain,Sébastien,Simon,Sylvain,Théo,Thibault,Thomas,Tristan,Valentin,
        Victor,Vincent,Xavier,Yann,Yves
        """)

    private static let gallicLast = list("""
        André,Aubert,Barbier,Baron,Benoît,Bernard,Bertrand,Blanc,Blanchard,Bonnet,Boucher,Bouvier,Boyer,Brun,Brunet,
        Carpentier,Chevalier,Clément,Colin,Collet,David,Denis,Dubois,Dufour,Dumas,Dumont,Dupont,Dupuis,Durand,Duval,
        Étienne,Fabre,Faure,Fontaine,Fournier,François,Gaillard,Garnier,Gauthier,Gérard,Girard,Giraud,Guérin,Guillaume,
        Henry,Hubert,Huet,Jacob,Jacquet,Joly,Lacroix,Lambert,Laurent,Leblanc,Leclerc,Lefebvre,Lefèvre,Legrand,Lemaire,
        Lemoine,Leroux,Leroy,Lucas,Marchand,Maréchal,Martin,Masson,Mathieu,Mercier,Meunier,Meyer,Michel,Morel,Moulin,
        Noël,Perrin,Petit,Philippe,Picard,Pierre,Poirier,Renard,Renaud,Rey,Richard,Rivière,Robert,Robin,Roche,Roger,
        Rolland,Rousseau,Roussel,Roux,Royer,Schmitt,Simon,Vasseur,Vidal,Vincent
        """)
}
