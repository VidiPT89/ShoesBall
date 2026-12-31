import Foundation

/// Builds footballer names from a nation's pools and refuses any pairing a real footballer is known by.
struct NameGenerator {
    private var used: Set<String> = []

    init() {}

    /// Registers names that already exist in a world, so that new ones do not repeat them.
    init(existing: [Player]) {
        for p in existing { used.insert(NameBlocklist.normalise(p.fullName)) }
    }

    mutating func next(nation: Nation, rng: inout SeededRandom) -> (first: String, last: String) {
        var candidate = draw(nation: nation, rng: &rng)
        var attempts = 0
        // After many attempts a repeated name is accepted; a blocked one never is.
        while attempts < 200 {
            let key = NameBlocklist.normalise(candidate.first + " " + candidate.last)
            let blocked = NameBlocklist.contains(normalised: key)
            if !blocked && (!used.contains(key) || attempts > 60) {
                used.insert(key)
                return candidate
            }
            candidate = draw(nation: nation, rng: &rng)
            attempts += 1
        }
        return (candidate.first, nation.adjective)
    }

    private func draw(nation: Nation, rng: inout SeededRandom) -> (first: String, last: String) {
        func flavour(_ rng: inout SeededRandom) -> NameFlavour {
            guard let second = nation.secondFlavour else { return nation.flavour }
            return rng.chance(0.3) ? second : nation.flavour
        }
        let first = rng.pick(NamePools.firstNames(flavour(&rng)))
        let last = rng.pick(NamePools.surnames(flavour(&rng)))
        return (first, last)
    }
}

/// Pairings of given name and surname that belong to well-known footballers, past and present.
/// The list exists only so that the generator can avoid them.
enum NameBlocklist {
    static func normalise(_ text: String) -> String {
        var folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        for (from, to) in [("ø", "o"), ("ł", "l"), ("ß", "ss"), ("đ", "d"), ("æ", "ae"), ("'", ""), ("-", " ")] {
            folded = folded.replacingOccurrences(of: from, with: to)
        }
        return folded
    }

    static func contains(_ fullName: String) -> Bool {
        contains(normalised: normalise(fullName))
    }

    static func contains(normalised key: String) -> Bool {
        lookup.contains(key)
    }

    private static let lookup: Set<String> = Set(entries)

    static let entries: [String] = {
        let text = lusophone + hispanic + italian + german + nordic + slavic + british + french
        return text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }()

    private static let lusophone = """
        cristiano ronaldo,bernardo silva,bruno fernandes,bruno alves,ruben dias,ruben neves,joao felix,joao cancelo,
        joao moutinho,joao mario,joao palhinha,joao neves,joao pereira,joao pinto,diogo jota,diogo costa,diogo dalot,
        diogo leite,rafael leao,rafael guerreiro,raphael guerreiro,goncalo ramos,goncalo guedes,goncalo inacio,
        ricardo carvalho,ricardo quaresma,ricardo pereira,ricardo costa,ricardo horta,rui costa,rui patricio,rui silva,
        rui barros,rui jorge,nuno gomes,nuno mendes,nuno tavares,nuno santos,pedro neto,pedro goncalves,pedro mendes,
        pedro barbosa,pedro pauleta,paulo sousa,paulo ferreira,paulo futre,paulo bento,luis figo,luis neto,luis castro,
        andre gomes,andre silva,andre almeida,andre santos,william carvalho,danilo pereira,jose fonte,jose mourinho,
        jose bosingwa,fabio coentrao,fabio carvalho,fabio silva,fabio vieira,vitor baia,vitor ferreira,vitor pereira,
        miguel veloso,miguel lopes,tiago mendes,tiago silva,thiago silva,hugo almeida,hugo viana,helder postiga,
        simao sabrosa,sergio conceicao,sergio oliveira,antonio silva,francisco trincao,francisco conceicao,
        francisco moura,gabriel jesus,gabriel martinelli,gabriel magalhaes,david luiz,daniel alves,renato sanches,
        marco silva,mateus nunes,matheus nunes,nelson semedo,nelson oliveira,jorge costa,jorge andrade,jorge mendes,
        manuel fernandes,raul meireles,tomas araujo,samuel costa,gil dias,afonso sousa,afonso moreira,henrique araujo,
        ivo pinto,carlos martins,fernando couto,fernando santos,roberto carlos,
        """

    private static let hispanic = """
        sergio ramos,sergio busquets,sergio garcia,sergio aguero,sergio romero,sergio reguilon,sergio canales,
        sergio leon,david villa,david silva,david de gea,fernando torres,fernando llorente,fernando hierro,
        fernando morientes,fernando redondo,raul gonzalez,raul garcia,raul jimenez,raul albiol,javier hernandez,
        javier mascherano,javier zanetti,javier saviola,javier pastore,pablo sarabia,pablo hernandez,pablo fornals,
        pablo zabaleta,pablo aimar,diego costa,diego lopez,diego godin,diego forlan,diego simeone,diego milito,
        diego maradona,jesus navas,jesus corona,juan mata,juan cuadrado,juan bernat,jordi alba,xabi alonso,
        marcos alonso,marcos llorente,marcos rojo,andres iniesta,andres guardado,andres escobar,carlos tevez,
        carlos vela,carlos soler,carlos puyol,carlos sanchez,alexis sanchez,alvaro morata,alvaro negredo,
        alvaro arbeloa,alvaro garcia,alberto moreno,hector bellerin,hector moreno,hector herrera,iker casillas,
        iker muniain,ivan zamorano,ivan helguera,cesar azpilicueta,cristian romero,cristian tello,daniel carvajal,
        daniel parejo,angel di maria,angel correa,antonio valencia,esteban cambiasso,luis suarez,luis enrique,
        luis garcia,luis hernandez,luis diaz,mario gomez,mario hermoso,mario kempes,martin demichelis,martin palermo,
        nicolas otamendi,nicolas gonzalez,nicolas dominguez,oscar cardozo,oscar rodriguez,pedro rodriguez,pedro leon,
        rafael marquez,ricardo rodriguez,roberto soldado,roberto torres,rodrigo moreno,rodrigo hernandez,ruben castro,
        ruben blanco,ruben garcia,ruben perez,ruben vargas,santiago arias,santiago gimenez,jose gimenez,jose callejon,
        jose reina,victor valdes,victor sanchez,francisco gento,gabriel batistuta,gabriel heinze,gonzalo higuain,
        gonzalo castro,guillermo ochoa,hugo sanchez,ignacio fernandez,joaquin sanchez,joaquin correa,jorge molina,
        jorge campos,julian alvarez,lucas vazquez,lucas perez,eduardo vargas,arturo vidal,emilio butragueno,
        ramon diaz,adrian lopez,miguel gutierrez,alejandro gomez,alejandro garnacho,james rodriguez,lionel messi,
        """

    private static let italian = """
        andrea pirlo,andrea barzagli,andrea belotti,andrea conti,andrea ranocchia,paolo rossi,giuseppe rossi,
        marco rossi,daniele de rossi,daniele conti,daniele rugani,francesco totti,francesco caputo,
        alessandro del piero,alessandro nesta,alessandro bastoni,alessandro florenzi,alessandro costacurta,
        filippo inzaghi,simone inzaghi,simone perrotta,simone zaza,gianluca zambrotta,gianluca mancini,
        gianluca scamacca,gianluca vialli,roberto mancini,roberto baggio,roberto donadoni,roberto gagliardini,
        antonio conte,antonio cassano,antonio candreva,antonio di natale,leonardo bonucci,leonardo spinazzola,
        giorgio chiellini,federico chiesa,federico dimarco,federico bernardeschi,federico marchetti,enrico chiesa,
        nicolo barella,nicolo zaniolo,lorenzo insigne,lorenzo pellegrini,luca pellegrini,luca toni,matteo pessina,
        matteo ferrari,matteo darmian,manuel locatelli,marco verratti,marco materazzi,marco tardelli,marco parolo,
        ciro immobile,domenico berardi,domenico criscito,paolo maldini,cesare maldini,mattia de sciglio,
        mattia perin,salvatore sirigu,salvatore esposito,riccardo montolivo,riccardo orsolini,riccardo ferri,
        stefano sensi,stefano fiore,vincenzo grifo,vincenzo montella,giacomo raspadori,giacomo bonaventura,
        emanuele giaccherini,walter zenga,giuseppe bergomi,giuseppe signori,giuseppe giannini,claudio marchisio,
        claudio gentile,fabio cannavaro,fabio quagliarella,fabio grosso,massimo oddo,massimo ambrosini,massimo donati,
        giulio donati,luigi riva,alberto gilardino,alberto aquilani,angelo peruzzi,giovanni di lorenzo,
        davide calabria,davide frattesi,samuele ricci,pietro vierchowod,silvio piola,tommaso pobega,dario marcolin,
        """

    private static let german = """
        thomas muller,gerd muller,hans muller,andreas muller,florian muller,manuel neuer,philipp lahm,michael ballack,
        lukas podolski,bastian schweinsteiger,toni kroos,marco reus,mario gotze,julian brandt,julian draxler,
        julian weigl,leon goretzka,kai havertz,timo werner,tobias werner,sebastian kehl,sebastian rode,sebastian rudy,
        kevin volland,kevin trapp,kevin kuranyi,andreas brehme,andreas moller,andreas wolf,andreas beck,
        christian ziege,christian fuchs,christoph kramer,christoph metzelder,fabian ernst,fabian schar,florian wirtz,
        florian neuhaus,jonas hofmann,jonas hector,klaus fischer,klaus allofs,lars bender,lars stindl,sven bender,
        marcel schmelzer,marcel sabitzer,marcel schafer,marcel jansen,markus babbel,matthias sammer,matthias ginter,
        max kruse,max meyer,niklas sule,nico schulz,nico schlotterbeck,oliver kahn,oliver bierhoff,oliver baumann,
        patrick herrmann,paul breitner,robin gosens,robin koch,simon rolfes,stefan effenberg,stefan kiessling,
        stefan kuntz,stefan reuter,thomas hassler,thomas hitzlsperger,thomas schneider,bernd schneider,bernd leno,
        bernd schuster,uwe seeler,wolfgang overath,michael lang,alexander meier,frank baumann,yann sommer,
        miroslav klose,jerome boateng,mats hummels,joshua kimmich,
        """

    private static let nordic = """
        christian eriksen,henrik larsson,sebastian larsson,emil forsberg,andreas christensen,morten olsen,
        jakob johansson,jonas olsson,martin olsson,daniel jensen,mathias jensen,sander berge,jens hauge,
        markus henriksen,sebastian andersson,erling haaland,martin odegaard,zlatan ibrahimovic,kasper schmeichel,
        peter schmeichel,simon kjaer,daniel agger,michael laudrup,brian laudrup,fredrik ljungberg,olof mellberg,
        victor lindelof,alexander isak,ole solskjaer,john riise,tore flo,joshua king,alexander sorloth,
        """

    private static let slavic = """
        luka modric,ivan perisic,ivan rakitic,ivan juric,nemanja vidic,nemanja matic,piotr zielinski,
        darko kovacevic,milan jovanovic,michal kadlec,jan sykora,ondrej kolar,filip novak,oleg ivanov,marko babic,
        lazar markovic,pavel nedved,tomas rosicky,milan baros,petr cech,jan koller,karel poborsky,robert lewandowski,
        jakub blaszczykowski,wojciech szczesny,krzysztof piatek,dusan vlahovic,dusan tadic,aleksandar mitrovic,
        aleksandar kolarov,andrei arshavin,igor akinfeev,marek hamsik,milan skriniar,stanislav lobotka,jan oblak,
        davor suker,mario mandzukic,mateo kovacic,tomas soucek,patrik schick,andriy shevchenko,oleg blokhin,
        """

    private static let british = """
        joe cole,ashley cole,joe hart,kyle walker,callum wilson,harry wilson,james wilson,ben white,luke shaw,
        reece james,daniel james,joe allen,ben davies,stuart pearce,paul robinson,jack robinson,callum robinson,
        scott parker,scott brown,michael dawson,craig dawson,matthew taylor,adam johnson,andrew johnson,
        bradley johnson,connor roberts,tyler roberts,tyler adams,lewis cook,jack harrison,liam cooper,harvey barnes,
        jacob murphy,josh murphy,ryan mason,ross stewart,darren fletcher,mark hughes,aaron hughes,robert green,
        joe lewis,daniel ward,joel ward,stephen ward,jamie ward,liam moore,luke moore,george evans,nathan baker,
        nathan collins,nathan wood,james collins,ben foster,ben turner,michael turner,matthew mills,rhys williams,
        harry kane,wayne rooney,david beckham,steven gerrard,frank lampard,paul scholes,ryan giggs,gareth bale,
        aaron ramsey,jack grealish,declan rice,jordan henderson,jordan pickford,john stones,john terry,rio ferdinand,
        michael owen,michael carrick,alan shearer,gary lineker,bobby charlton,bobby moore,harry maguire,james milner,
        jamie vardy,jamie carragher,marcus rashford,raheem sterling,phil foden,bukayo saka,jude bellingham,
        kieran trippier,andrew robertson,scott mctominay,kenny dalglish,george best,roy keane,robbie keane,
        """

    private static let french = """
        laurent blanc,thomas meunier,loic perrin,xavier mercier,thierry henry,olivier giroud,antoine griezmann,
        adrien rabiot,lucas hernandez,lucas digne,hugo lloris,raphael varane,paul pogba,florent malouda,
        sylvain wiltord,didier deschamps,robert pires,nicolas anelka,louis saha,mathieu valbuena,mathieu debuchy,
        laurent koscielny,clement lenglet,theo hernandez,jules kounde,aurelien tchouameni,loic remy,
        alexandre lacazette,sebastien haller,sebastien frey,vincent kompany,thomas vermaelen,thomas lemar,
        fabien barthez,gael clichy,nicolas pepe,corentin tolisso,edouard mendy,etienne capoue,guillaume hoarau,
        olivier dacourt,zinedine zidane,kylian mbappe,karim benzema,franck ribery,michel platini,eric cantona,
        patrick vieira,claude makelele,marcel desailly,lilian thuram,david trezeguet,ousmane dembele,eden hazard,
        kevin de bruyne,romelu lukaku,
        """
}
