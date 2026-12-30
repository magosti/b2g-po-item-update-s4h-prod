# Guida operativa – Sviluppo iFlow SAP Integration Suite (Cloud Integration)

> File di riferimento che Claude legge **prima di ogni sviluppo** in questa cartella.
> Scopo: produrre un file `.zip` importabile direttamente in SAP Integration Suite
> (*Design → Package → Artifacts → Add → Integration Flow → Upload*) e deployabile senza modifiche,
> salvo i parametri esternalizzati (*Configure*).

---

## 0. Indice

1. Modo di lavorare (processo)
2. Input attesi nella cartella
3. Quando fermarsi e chiedere
4. Principi di design (linee guida e best practice SAP)
5. Gerarchia dei componenti: prima gli step standard, gli script per ultimi
6. Ottimizzazione: niente chiamate inutili
7. Manutenibilità post deploy
8. Struttura tecnica del pacchetto `.zip`
9. Struttura del file `.iflw` (BPMN2 + estensioni `ifl:`)
10. Catalogo delle versioni dei componenti (`cmdVariantUri`)
11. Esternalizzazione dei parametri (`parameters.prop` / `parameters.propdef`)
12. Linee guida per gli script Groovy
13. Mapping (Message Mapping / XSLT)
14. Naming convention
15. Gestione degli errori e logging
16. Sicurezza
17. Validazione prima della consegna (checklist)
18. Creazione dello `.zip`
19. Cosa consegnare in chat
20. Errori da evitare (lezioni apprese)
21. Scheda del progetto corrente (da compilare per ogni sviluppo)
22. Pattern consolidati: job ABAP → CPI e API SOAP asincrone di S/4HANA Public Cloud

---

## 1. Modo di lavorare (processo)

Per ogni richiesta seguire **sempre** queste fasi, nell'ordine:

1. **Lettura del materiale.** Leggere tutti i file della cartella: analisi funzionali (`.docx`, `.xlsx`, `.pdf`),
   contratti API (`.edmx`, `.wsdl`, `.xsd`, `.json`/OpenAPI), esempi di payload, `.zip` di iFlow esistenti.
   Ogni archivio va estratto **in una cartella temporanea nuova e vuota**, mai nella cartella di lavoro.
2. **Analisi e domande.** Riepilogare in chat il flusso che si è capito (sorgente → trasformazioni → destinazioni),
   elencare assunzioni e dubbi. Se ci sono dubbi bloccanti (vedi §3) **fermarsi e chiedere** prima di generare.
3. **Progettazione.** Proporre in chat lo schema del flusso (elenco degli step in ordine, Local Integration Process,
   adapter, parametri esternalizzati). Per flussi non banali attendere conferma.
4. **Sviluppo.** Generare i file in una cartella di build temporanea (mai dentro la cartella di lavoro), rispettando §8–§13.
5. **Validazione.** Eseguire la checklist del §17 con controlli automatici (script) e non solo a occhio.
6. **Packaging.** Creare lo `.zip` secondo il §18 nella cartella di lavoro.
7. **Consegna.** Riepilogo in chat secondo il §19.

Se si parte da uno `.zip` esistente ("flusso in stato avanzato"):
- **non riscrivere da zero**: modificare l'esistente mantenendo gli ID degli elementi BPMN, le posizioni nel diagramma
  e le versioni dei componenti dove non serve cambiarle;
- incrementare `Bundle-Version` nel `MANIFEST.MF` (es. `1.0.0` → `1.0.1`, o `1.1.0` per modifiche funzionali);
- elencare in chat le differenze rispetto all'originale (step aggiunti, modificati, rimossi).

---

## 2. Input attesi nella cartella

| Tipo file | Uso |
|---|---|
| `.docx` / `.xlsx` / `.pdf` | Analisi funzionale e tecnica, tracciati record, regole di mapping, valori di default |
| `.edmx` | Metadati OData (V2/V4): entity set, chiavi, proprietà, navigazioni, funzioni → `$select`, `$filter`, `$expand`, XSD di mapping |
| `.wsdl` / `.xsd` | Servizi SOAP / strutture XML → adapter SOAP, sorgente o destinazione dei mapping |
| `.json` / OpenAPI | API REST → adapter HTTP/OpenConnectors, conversione JSON↔XML |
| payload di esempio | Test mentale dei mapping, definizione degli XSD |
| `.zip` iFlow | Base da modificare, oppure riferimento per stile, versioni dei componenti e convenzioni del tenant |

I file `.wsdl`, `.xsd` ed `.edmx` usati dagli step vanno copiati nelle cartelle `src/main/resources/wsdl|xsd|edmx`
del pacchetto, così il flusso resta autonomo.

---

## 3. Quando fermarsi e chiedere

Fermarsi e chiedere (con domande chiuse e opzioni quando possibile) se:

- manca o è ambiguo un **requisito funzionale** (filtri, regole di mapping, chiavi, gestione dei duplicati, ordinamento);
- non è chiaro il **trigger** (Timer/Scheduler, HTTPS on demand, SFTP polling, JMS, evento, IDoc, ProcessDirect);
- non è chiaro il **tipo di autenticazione** verso i sistemi (Basic, OAuth2 Client Credentials, certificato, Principal Propagation);
- il **comportamento in errore** non è definito (rilanciare l'errore al chiamante, notifica, retry, coda JMS, scarto e prosecuzione);
- **volumi e frequenze** possono cambiare il design (paging, streaming, splitter parallelo, JMS);
- servono **dati persistenti** tra esecuzioni (delta, timestamp ultimo run) → Data Store / Variable / Number Range:
  confermare la scelta;
- lo sviluppo richiede **componenti fuori dal pacchetto** (Value Mapping, Script Collection, Credential, Keystore,
  Number Range, JMS Queue): vanno nominati e segnalati all'utente, non dati per scontati;
- l'analisi è in **contraddizione** con i file tecnici (es. campo inesistente nell'EDMX);
- si sta per usare uno **script** dove forse esiste uno step standard alternativo ma con limiti: proporre e chiedere.

Non chiedere per scelte con un default ragionevole: applicare il default e dichiararlo nel riepilogo.

---

## 4. Principi di design (linee guida e best practice SAP)

Riferimento: *SAP Integration Suite – Integration Flow Design Guidelines* e i flussi d'esempio della guida
(*Integration Flow Design Guidelines* package nel Discover). Principi applicati:

1. **Modularità.** Main Integration Process snello; la logica riutilizzabile o logicamente separata va in
   **Local Integration Process** (LIP) richiamati con *Process Call*. Per logica condivisa tra più iFlow usare
   *ProcessDirect* (iFlow separati) o *Script Collection*.
2. **Leggibilità.** Ogni step ha un nome parlante (vedi §14). Diagramma ordinato da sinistra a destra, senza linee incrociate.
3. **Configurabilità.** Tutto ciò che cambia tra ambienti (DEV/QAS/PRD) è esternalizzato (§11). Nessun hostname,
   path, utente, alias o valore di business "magico" cablato.
4. **Disaccoppiamento.** Per scenari asincroni con requisiti di affidabilità usare JMS (Exactly Once / retry)
   invece di logiche di retry manuali.
5. **Gestione errori esplicita.** Ogni Integration Process con logica non banale ha un *Exception Subprocess* (§15).
6. **Stateless di default.** Persistenza (Data Store, Variable) solo se richiesta, con retention definita.
7. **Standard prima del custom** (§5).
8. **Tracciabilità.** Uso di `SAP_ApplicationID`, `SAP_Sender`, `SAP_Receiver`, `SAP_MessageType` (Content Modifier → header)
   per rendere i messaggi ricercabili nel Message Monitoring.
9. **Header HTTP puliti.** *Allowed Header(s)* a livello di Runtime Configuration solo con gli header necessari;
   rimuovere header e property interni prima delle chiamate esterne se non devono uscire.
10. **Transazionalità.** `transactionalHandling` = `Not Required` salvo l'uso di JMS/JDBC che la richieda.

---

## 5. Gerarchia dei componenti: prima gli step standard, gli script per ultimi

Ordine di preferenza per ogni esigenza:

| Esigenza | 1ª scelta (standard) | Ultima risorsa |
|---|---|---|
| Impostare header/property/body | **Content Modifier** (Constant, XPath, Expression `${...}`, Header, Property, Number Range) | Script |
| Instradamento condizionale | **Router** (condizioni XML/Non-XML) | Script |
| Filtrare nodi XML | **Filter** (XPath) | Script |
| Trasformazione strutturale | **Message Mapping** grafico o **XSLT Mapping** | Groovy |
| Regole sui singoli campi (concat, substring, condizioni, date, costanti, transcodifiche) | **Funzioni standard del Message Mapping** (§13.1) | UDF Groovy, poi script |
| Conversione formato | **JSON↔XML Converter**, **CSV↔XML Converter**, **EDI** converter | Script |
| Codifica | **Base64/GZIP/ZIP/MIME Encoder–Decoder** | Script |
| Suddivisione / ricomposizione | **General/Iterating Splitter**, **Gather**, **Aggregator**, **Multicast** | Script |
| Arricchimento da altro sistema | **Content Enricher** (combine / enrich su chiave) | Request-Reply + script |
| Chiamata sincrona | **Request-Reply** | – |
| Invio senza risposta | **Send** | – |
| Lookup valori | **Value Mapping** (funzione nel Message Mapping) | Mappa nel codice |
| Persistenza | **Data Store** (Write/Get/Select/Delete), **Write Variable** | – |
| Validazione | **XML Validator**, **EDI Validator** | Script |
| Loop | **Looping Process Call** (paging OData: *Process in Pages*) | Script |
| Deduplica | **Idempotent Process Call** | Data Store custom |

**Uno script Groovy è ammesso solo se**:
- la logica non è ottenibile con gli step standard, oppure lo è solo con una catena di step che peggiora
  leggibilità o performance (es. costruire dinamicamente un `$filter` da una lista variabile, calcoli complessi,
  aggregazioni non esprimibili in mapping);
- oppure per funzioni personalizzate (*User Defined Function*) dentro un Message Mapping.

Ogni script introdotto va **giustificato in chat** (perché non uno step standard).
Non usare JavaScript: solo Groovy.

---

## 6. Ottimizzazione: niente chiamate inutili

- **OData**: sempre `$select` con i soli campi necessari; `$filter` lato server (mai scaricare tutto e filtrare in CPI);
  `$expand` invece di N chiamate figlie quando la navigazione esiste nell'EDMX; `$top`/paging
  (*Process in Pages* nell'adapter OData + Looping Process Call) per i grandi volumi.
- **Evitare il pattern N+1**: niente chiamate dentro un loop/splitter per ogni record se un'unica chiamata con `$filter`
  `in`/`or` multiplo (o `$batch`) può restituire tutto. Raccogliere prima le chiavi distinte, poi una sola chiamata
  (eventualmente a blocchi se il filtro diventa troppo lungo – limite URL ~ 8 KB).
- **Content Enricher** per unire dati di lookup a quelli principali in un solo passaggio.
- **Chiamate condizionali**: Router prima di una chiamata che può essere saltata (es. nessun record da elaborare →
  fine immediata senza invocare la destinazione).
- **Streaming**: abilitare lo streaming dove disponibile (Splitter, XML Validator, XPath semplici) e leggere i body
  negli script come `Reader`/stream e non come `String` per payload grandi.
- **Splitter**: *Parallel Processing* solo se l'ordine non conta e la destinazione regge il carico; impostare
  *Stop on Exception* in modo coerente con i requisiti.
- **Payload snello**: ridurre il body (Filter/Mapping) prima delle conversioni e delle chiamate successive.
- **Niente log del payload** in produzione (vedi §15): costa memoria e spazio nel database del tenant.
- **Timeout** sensati ed esternalizzati per ogni adapter receiver.
- **Riuso delle connessioni**: un solo receiver per sistema/endpoint, non duplicati senza motivo.

---

## 7. Manutenibilità post deploy

- Parametri esternalizzati con **nomi chiari** e solo quelli che hanno senso cambiare (§11).
- Ogni step con **nome parlante**; LIP con nome che descrive la funzione (`LIP_Get_BusinessPartners`).
- Script brevi, una responsabilità per script, commento di testata con input/output (§12).
- `metainfo.prop` con una `description` che spieghi il flusso in una riga.
- Nessun elemento orfano (step non collegati, parametri non usati, file in `resources` non referenziati).
- Messaggi d'errore espliciti e in chiaro (cosa è fallito, quale chiave, quale sistema).
- Custom Header Properties (`messageLog.addCustomHeaderProperty`) per le chiavi di business utili alla ricerca
  nel monitoring (es. numero documento, società) – con parsimonia.

---

## 8. Struttura tecnica del pacchetto `.zip`

Struttura verificata da un export reale del tenant (le entry dello zip sono **alla radice**, senza cartella contenitore):

```
<IFLOW_ID>.zip
├── .project
├── metainfo.prop
├── META-INF/
│   └── MANIFEST.MF
└── src/
    └── main/
        └── resources/
            ├── parameters.prop
            ├── parameters.propdef
            ├── scenarioflows/
            │   └── integrationflow/
            │       └── <NomeIflow>.iflw
            ├── script/         (*.groovy)           – solo se presenti
            ├── mapping/        (*.mmap, *.xsl)      – solo se presenti
            ├── xsd/            (*.xsd)              – solo se presenti
            ├── wsdl/           (*.wsdl)             – solo se presenti
            ├── edmx/           (*.edmx)             – solo se presenti
            └── json/           (*.json)             – solo se presenti
```

### 8.1 `.project`
```xml
<?xml version="1.0" encoding="UTF-8"?><projectDescription>
   <name><IFLOW_ID></name>
   <comment/>
   <projects/>
   <buildSpec>
      <buildCommand>
         <name>org.eclipse.jdt.core.javabuilder</name>
         <arguments/>
      </buildCommand>
   </buildSpec>
   <natures>
      <nature>org.eclipse.jdt.core.javanature</nature>
      <nature>com.sap.ide.ifl.project.support.project.nature</nature>
      <nature>com.sap.ide.ifl.bsn</nature>
   </natures>
</projectDescription>
```

### 8.2 `metainfo.prop`
```
#Store metainfo properties
#<data UTC>
description=<Descrizione in una riga del flusso>
```

### 8.3 `META-INF/MANIFEST.MF`
- `Bundle-SymbolicName` = **ID dell'iFlow** (univoco nel tenant; se esiste già un artefatto con lo stesso ID l'upload fallisce).
- `Bundle-Name` = nome visualizzato.
- Righe max 72 byte: le continuazioni iniziano con **un singolo spazio**. Il file termina con una riga vuota.
- Encoding UTF-8 senza BOM, fine riga CRLF o LF (coerente in tutto il file).
- `Import-Package`: copiare quello standard qui sotto (è quello generato dal tool web; non serve adattarlo agli step usati).

```
Manifest-Version: 1.0
Bundle-ManifestVersion: 2
Bundle-Name: <IFLOW_NAME>
Bundle-SymbolicName: <IFLOW_ID>
Bundle-Version: 1.0.0
SAP-BundleType: IntegrationFlow
SAP-NodeType: IFLMAP
SAP-RuntimeProfile: iflmap
Import-Package: com.sap.esb.application.services.cxf.interceptor,com.sap
 .esb.security,com.sap.it.op.agent.api,com.sap.it.op.agent.collector.cam
 el,com.sap.it.op.agent.collector.cxf,com.sap.it.op.agent.mpl,javax.jms,
 javax.jws,javax.wsdl,javax.xml.bind.annotation,javax.xml.namespace,java
 x.xml.ws,org.apache.camel,org.apache.camel.builder,org.apache.camel.com
 ponent.cxf,org.apache.camel.model,org.apache.camel.processor,org.apache
 .camel.processor.aggregate,org.apache.camel.spring.spi,org.apache.commo
 ns.logging,org.apache.cxf.binding,org.apache.cxf.binding.soap,org.apach
 e.cxf.binding.soap.spring,org.apache.cxf.bus,org.apache.cxf.bus.resourc
 e,org.apache.cxf.bus.spring,org.apache.cxf.buslifecycle,org.apache.cxf.
 catalog,org.apache.cxf.configuration.jsse,org.apache.cxf.configuration.
 spring,org.apache.cxf.endpoint,org.apache.cxf.headers,org.apache.cxf.in
 terceptor,org.apache.cxf.management.counters,org.apache.cxf.message,org
 .apache.cxf.phase,org.apache.cxf.resource,org.apache.cxf.service.factor
 y,org.apache.cxf.service.model,org.apache.cxf.transport,org.apache.cxf.
 transport.common.gzip,org.apache.cxf.transport.http,org.apache.cxf.tran
 sport.http.policy,org.apache.cxf.workqueue,org.apache.cxf.ws.rm.persist
 ence,org.apache.cxf.wsdl11,org.osgi.framework,org.slf4j,org.springframe
 work.beans.factory.config,com.sap.esb.camel.security.cms,org.apache.cam
 el.spi,com.sap.esb.webservice.audit.log,com.sap.esb.camel.endpoint.conf
 igurator.api,com.sap.esb.camel.jdbc.idempotency.reorg,javax.sql,org.apa
 che.camel.processor.idempotent.jdbc,org.osgi.service.blueprint
Origin-Bundle-Name: <IFLOW_NAME>
Origin-Bundle-SymbolicName: <IFLOW_ID>

```
(`Origin-Bundle-SymbolicName` va spezzato a 72 byte come le altre righe lunghe.)

---

## 9. Struttura del file `.iflw` (BPMN2 + estensioni `ifl:`)

Namespace di radice:
```xml
<bpmn2:definitions xmlns:bpmn2="http://www.omg.org/spec/BPMN/20100524/MODEL"
  xmlns:bpmndi="http://www.omg.org/spec/BPMN/20100524/DI"
  xmlns:dc="http://www.omg.org/spec/DD/20100524/DC"
  xmlns:di="http://www.omg.org/spec/DD/20100524/DI"
  xmlns:ifl="http:///com.sap.ifl.model/Ifl.xsd"
  xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" id="Definitions_1">
```

Sezioni, nell'ordine:

1. **`bpmn2:collaboration id="Collaboration_1"`**
   - `extensionElements` con la Runtime Configuration (`cmdVariantUri` = `IFlowConfiguration`, `log`,
     `returnExceptionToSender`, `allowedHeaderList`, `httpSessionHandling`, CORS, `ServerTrace`, ...).
   - **`bpmn2:participant`**:
     - sender: `ifl:type="EndpointSender"` (es. `Participant_1`, nome del sistema mittente);
     - receiver: `ifl:type="EndpointRecevier"` (sì, con il refuso SAP "Recevier": **non correggerlo**);
     - un participant `ifl:type="IntegrationProcess"` con `processRef` per ogni processo (main + LIP).
   - **`bpmn2:messageFlow`** = adapter: `sourceRef`/`targetRef` tra participant e start event (sender) o tra
     service task e participant (receiver). Tutte le proprietà dell'adapter come `ifl:property` key/value.
2. **`bpmn2:process`** – uno per Integration Process e uno per ogni LIP:
   - `extensionElements` con `cmdVariantUri` del processo, `transactionalHandling`, `transactionTimeout`;
   - `bpmn2:startEvent` / `bpmn2:endEvent` (con `messageEventDefinition` per i message event);
   - `bpmn2:callActivity` per gli step (Content Modifier, Script, Mapping, Router-branch step, Splitter, ...),
     identificati da `activityType` + `cmdVariantUri`;
   - `bpmn2:serviceTask` per Request-Reply / Send / Content Enricher (`activityType` = `ExternalCall` / `Send` / `Enricher`);
   - `bpmn2:exclusiveGateway` (Router) + `bpmn2:sequenceFlow` con `conditionExpression` e `GatewayRoute`;
   - `bpmn2:subProcess` per l'Exception Subprocess (`ErrorEventSubProcessTemplate`) con `startEvent` + `errorEventDefinition`;
   - `bpmn2:sequenceFlow id sourceRef targetRef`; ogni nodo ha `<bpmn2:incoming>`/`<bpmn2:outgoing>` coerenti.
3. **`bpmndi:BPMNDiagram`** – per **ogni** participant, process, step, evento e gateway serve un `bpmndi:BPMNShape`
   con `dc:Bounds`; per ogni `sequenceFlow` e `messageFlow` un `bpmndi:BPMNEdge` con `di:waypoint`.
   Senza diagramma completo l'editor web non apre il flusso.

Esempi di frammenti reali:

```xml
<!-- Step Script -->
<bpmn2:callActivity id="CallActivity_319" name="Build JSON Value Array">
  <bpmn2:extensionElements>
    <ifl:property><key>scriptFunction</key><value/></ifl:property>
    <ifl:property><key>scriptBundleId</key><value/></ifl:property>
    <ifl:property><key>componentVersion</key><value>1.1</value></ifl:property>
    <ifl:property><key>activityType</key><value>Script</value></ifl:property>
    <ifl:property><key>cmdVariantUri</key><value>ctype::FlowstepVariant/cname::GroovyScript/version::1.1.2</value></ifl:property>
    <ifl:property><key>subActivityType</key><value>GroovyScript</value></ifl:property>
    <ifl:property><key>script</key><value>Build JSON value array.groovy</value></ifl:property>
  </bpmn2:extensionElements>
  <bpmn2:incoming>SequenceFlow_6</bpmn2:incoming>
  <bpmn2:outgoing>SequenceFlow_359</bpmn2:outgoing>
</bpmn2:callActivity>

<!-- Sequence flow + edge -->
<bpmn2:sequenceFlow id="SequenceFlow_378" sourceRef="ServiceTask_377" targetRef="CallActivity_64"/>
<bpmndi:BPMNEdge bpmnElement="SequenceFlow_378" id="BPMNEdge_SequenceFlow_378"
    sourceElement="BPMNShape_ServiceTask_377" targetElement="BPMNShape_CallActivity_64">
  <di:waypoint x="..." xsi:type="dc:Point" y="..."/>
  <di:waypoint x="..." xsi:type="dc:Point" y="..."/>
</bpmndi:BPMNEdge>
```

Convenzioni di layout per i nuovi flussi:
- step `100×60`, eventi `32×32`, gateway `40×40`, participant `100×140`;
- passo orizzontale ~150 px tra step, flusso principale su una riga; LIP in pool separati sotto il main;
- l'Integration Process (pool) deve contenere geometricamente tutti i suoi elementi;
- ID univoci in tutto il file (`CallActivity_<n>`, `ServiceTask_<n>`, `SequenceFlow_<n>`, `MessageFlow_<n>`, ...).

**Strategia di generazione**: per ogni tipo di step copiare il set completo di `ifl:property` da un iFlow reale
(gli `.zip` forniti) o da un template noto, e cambiare solo i valori. Non omettere proprietà: le proprietà mancanti
possono rendere lo step non apribile o non deployabile. Se per uno step non c'è un esempio affidabile,
**segnalarlo all'utente** e proporre di esportare dal tenant un flusso minimo con quello step, da usare come template.

### 9.1 Regola critica: nessun valore vuoto dove la webapp mostra un default

**Caso reale.** Un flusso generato era corretto, ma uno step aveva una proprietà con `<value/>` vuoto.
L'editor web mostrava nel campo il valore di default, quindi sembrava valorizzato e corretto, ma la validazione
segnalava errore. Modificare il campo nella UI non risolveva. L'unica soluzione è stata duplicare l'intero blocco
(un subprocess completo) dalla UI e cancellare quello generato. La copia fatta dall'editor riscrive l'XML con i
valori espliciti.

**Causa.** L'editor visualizza un default quando il valore salvato manca o è vuoto. La validazione e il runtime,
invece, leggono il valore effettivamente salvato nel `.iflw`, che è vuoto, e lo considerano mancante o non valido.
UI e file non coincidono, e dalla UI il problema non si vede.

**Regole obbligatorie:**
1. Ogni `ifl:property` che nella UI ha un default (dropdown, checkbox, campo numerico, timeout, modalità, flag)
   va scritta nel `.iflw` con il **valore esplicito**, come lo salverebbe l'editor. Esempi: `false`/`true` invece di vuoto,
   `Not Required`, `30`, `Info`, la voce del dropdown selezionata.
2. `<value/>` è ammesso **solo** quando nell'esportazione reale dello stesso componente, alla stessa versione,
   quella proprietà è vuota. Tipicamente sono campi di testo libero opzionali: descrizione, proxy, header aggiuntivi.
3. Il riferimento è sempre un template reale esportato dal tenant: stesse chiavi, stesso ordine, stessi valori di default.
   **Non si "alleggerisce" un componente togliendo o svuotando proprietà.**
4. La regola vale per **tutti** i livelli: Runtime Configuration (`collaboration`), `process`, Local Integration Process,
   Exception Subprocess (`subProcess`), eventi (start/end/error), step, gateway e rami, adapter (`messageFlow`).
   Sui contenitori (subprocess, processi) il problema non si vede finché non si valida, e costringe a rifare tutto il blocco.
5. Se non c'è un template affidabile per un componente, quindi non si sa quali valori espliciti scrivere,
   **fermarsi e chiedere** l'export di un flusso minimo con quel componente, invece di indovinare.
6. Ogni parametro esternalizzato (`{{...}}`) deve avere un valore non vuoto in `parameters.prop`. Se il valore
   reale non è noto, usare un segnaposto evidente (§11) e segnalarlo all'utente.

---

## 10. Catalogo delle versioni dei componenti (`cmdVariantUri`)

Versioni osservate in un export reale del tenant (dicembre 2026). Usare queste salvo diversa indicazione
o versione più recente trovata in uno `.zip` fornito. **Non inventare numeri di versione**: se un componente non è
in tabella, ricavarlo da un esempio o chiedere.

| Componente | `cmdVariantUri` | `componentVersion` |
|---|---|---|
| iFlow Runtime Config | `ctype::IFlowVariant/cname::IFlowConfiguration/version::1.2.4` | 1.2 |
| Integration Process | `ctype::FlowElementVariant/cname::IntegrationProcess/version::1.2.1` | 1.2 |
| Local Integration Process | `ctype::FlowElementVariant/cname::LocalIntegrationProcess/version::1.1.3` | 1.1 |
| Exception Subprocess | `ctype::FlowstepVariant/cname::ErrorEventSubProcessTemplate/version::1.1.0` | 1.1 |
| Error Start Event | `ctype::FlowstepVariant/cname::ErrorStartEvent` | – |
| Start Event (LIP) | `ctype::FlowstepVariant/cname::StartEvent` | – |
| End Event (LIP) | `ctype::FlowstepVariant/cname::EndEvent/version::1.0.0` | 1.0 |
| Message Start Event | `ctype::FlowstepVariant/cname::MessageStartEvent/version::1.0` | 1.0 |
| Message End Event | `ctype::FlowstepVariant/cname::MessageEndEvent/version::1.1.0` | 1.1 |
| Content Modifier | `ctype::FlowstepVariant/cname::Enricher/version::1.6.6` | 1.6 |
| Groovy Script | `ctype::FlowstepVariant/cname::GroovyScript/version::1.1.2` | 1.1 |
| Message Mapping | `ctype::FlowstepVariant/cname::MessageMapping/version::1.3.1` | 1.3 |
| Router | `ctype::FlowstepVariant/cname::ExclusiveGateway/version::1.1.2` | 1.1 |
| Route (ramo del router) | `ctype::FlowstepVariant/cname::GatewayRoute/version::1.0.0` | 1.0 |
| General Splitter | `ctype::FlowstepVariant/cname::GeneralSplitter/version::1.5.0` | 1.5 |
| Gather | `ctype::FlowstepVariant/cname::Gather/version::1.2.0` | 1.2 |
| Request-Reply | `ctype::FlowstepVariant/cname::ExternalCall/version::1.0.4` | 1.0 |
| Process Call | `ctype::FlowstepVariant/cname::NonLoopingProcess/version::1.0.3` | 1.0 |
| XML→JSON Converter | `ctype::FlowstepVariant/cname::XmlToJsonConverter/version::1.0.8` | 1.0 |
| HTTPS Sender | `ctype::AdapterVariant/cname::sap:HTTPS/tp::HTTPS/mp::None/direction::Sender/version::1.5.3` | 1.5 |
| OData V2 Receiver | `ctype::AdapterVariant/cname::sap:HCIOData/tp::HTTP/mp::OData V2/direction::Receiver/version::1.32.1` | 1.32 |
| Send (chiamata one-way) | `ctype::FlowstepVariant/cname::Send/version::1.0.4` | 1.0 |
| Poll Enrich (lettura SFTP a richiesta) | `ctype::FlowstepVariant/cname::PollEnrich/version::1.1.0` | 1.1 |
| Data Store Write | `ctype::FlowstepVariant/cname::put/version::1.4.0` | 1.4 |
| SFTP (Poll Enrich) | `ctype::AdapterVariant/cname::sap:PollingSFTP/tp::SFTP/mp::File/direction::Sender/version::1.10.0` | 1.10 |
| Mail Receiver | `ctype::AdapterVariant/cname::sap:Mail/tp::SMTP/mp::None/direction::Receiver/version::1.13.0` | 1.13 |
| SOAP 1.x Receiver (sincrono) | `ctype::AdapterVariant/cname::sap:SOAP/tp::HTTP/mp::SOAP 1.x/direction::Receiver/version::1.15.0` | 1.15 |
| SOAP **SAP RM** Receiver (asincrono) | creato nella webapp, dicembre 2026 – ricavare la stringa esatta dall'export del tenant | – |
| OData V4 Receiver | `ctype::AdapterVariant/cname::sap:HCIOData/tp::HTTP/mp::OData V4/direction::Receiver/version::1.23.1` (template: `test_odata_v4.zip`) | 1.23 |

Altri componenti utilizzabili (versione da ricavare da un esempio): Timer/Start Timer, Looping Process Call,
Content Enricher, Filter, XSLT Mapping, JSON→XML, CSV↔XML, Base64/ZIP encoder, Write Variable,
Idempotent Process Call, Multicast, Aggregator, adapter HTTP / JMS / ProcessDirect / IDoc / SuccessFactors / OData V4.

> Per gli adapter con WSDL (SOAP) conviene creare l'adapter **una volta nella webapp** e usare l'export del tenant
> come template: le proprietà interne (`soapWsdlURL`, `soapServiceName`, `soapWsdlPortName`, `operationName`, ...) sono
> molte e difficili da indovinare.

---

## 11. Esternalizzazione dei parametri (`parameters.prop` / `parameters.propdef`)

Nel `.iflw` un valore esternalizzato si scrive `{{Nome Parametro}}`.
Ogni parametro usato deve comparire **in entrambi** i file:

**`parameters.prop`** (formato Java properties: spazi, `:` e `=` nelle chiavi/valori vanno escapati con `\`):
```
#
#<data>
S4\ Address=https\://<host>/sap/opu/odata/sap/API_XXX_SRV
S4\ Credential=S4_TECH_USER
Timeout\ S4=3
```

**`parameters.propdef`**:
```xml
<?xml version="1.0" encoding="UTF-8" standalone="no"?><parameters>
  <parameter>
    <key/>
    <name>S4 Address</name>
    <type>xsd:string</type>          <!-- xsd:string | xsd:integer | xsd:boolean -->
    <isRequired>false</isRequired>
    <constraint/>
    <description/>
    <additionalMetadata/>
  </parameter>
  ...
  <param_references>
    <reference attribute_category="S4HANA.Receiver.System"
      attribute_id="ctype::AdapterVariant/cname::HCIOData/tp::HTTP/mp::OData V2/direction::Receiver/version::1.32.1/attrId::address"
      attribute_uilabel="Address" param_key="S4 Address"/>
    <reference attribute_category="Sender" attribute_id="/attrId::urlPath" attribute_uilabel="" param_key="URL Path"/>
  </param_references>
</parameters>
```
- `attribute_category` = `<NomeParticipant>[.Receiver.System|.Receiver.Auth]` oppure `Sender`.
- `attribute_id` = `cmdVariantUri` dell'adapter **senza** il prefisso `sap:` nel `cname` + `/attrId::<chiave property>`.

Regole:
- Esternalizzare: indirizzi, path, credential alias, timeout, directory/filename, utenti destinatari mail,
  schedulazione del timer, user role del sender, flag funzionali che il cliente può voler cambiare.
- **Non** esternalizzare costanti tecniche che non cambiano mai.
- Nomi parametri: parlanti, in Title Case con spazi, con prefisso del sistema (`S4 Address`, `SFTP Directory`).
- Valori di default: quelli di DEV se noti, altrimenti segnaposto evidenti (es. `<to_be_configured>`) e
  segnalati in chat. Mai credenziali reali: solo **alias** di Security Material.
- Un parametro = una chiave. Mai usare un valore (es. un URL o un numero) come nome di parametro.
- Nessun parametro orfano: ogni voce in `.prop`/`.propdef` deve essere usata nel `.iflw` e viceversa.

---

## 12. Linee guida per gli script Groovy

Template:
```groovy
import com.sap.gateway.ip.core.customdev.util.Message

/*
 * <Nome flusso> – <scopo dello script in una riga>
 * Input : <body/header/property letti>
 * Output: <body/header/property scritti>
 * Motivo script: <perché non è stato usato uno step standard>
 */
Message processData(Message message) {
    def body = message.getBody(java.io.Reader)   // stream, non String, per payload grandi
    // ...
    message.setProperty("NomeProperty", valore)
    return message
}
```
- Nome file = nome funzionale con estensione `.groovy`; funzione `processData` (o nome esplicito in `scriptFunction`).
- Una responsabilità per script; niente logica di business nascosta in script se esprimibile in mapping.
- Usare `XmlSlurper`/`JsonSlurper`/`StreamingMarkupBuilder`/`JsonOutput`; niente `XmlParser` su payload grandi.
- Errori: `throw new IllegalStateException("messaggio chiaro con chiave")` → gestiti dall'Exception Subprocess.
- Logging solo tramite `messageLogFactory` e solo se utile; payload come allegato **solo** dietro un flag
  esternalizzato (es. property `Log Payload` = `false` di default).
- Nessuna credenziale nel codice: se servono, `ITApiFactory.getService(SecureStoreService)` con alias esternalizzato.
- Niente librerie esterne (`.jar`) se non concordato.
- Compatibile con Groovy 2.4 (runtime standard) salvo iFlow configurato su Groovy 4.
- **Niente variabili al livello radice dello script** (es. `final int X = 30` fuori da ogni funzione): CPI invoca
  direttamente `processData`, e quelle variabili non sono visibili dentro le funzioni. Le costanti vanno dichiarate dentro
  `processData` (e passate come argomento) oppure con `@groovy.transform.Field`.
- Test locale (se consentito dall'utente): `groovy-all-2.4.x.jar` da Maven Central (verificare lo SHA1) + JRE 8 + stub della classe
  `com.sap.gateway.ip.core.customdev.util.Message`, con payload simulati delle risposte OData/Gather.

---

## 13. Mapping (Message Mapping / XSLT)

- Mapping strutturali XML→XML: **Message Mapping grafico** (`.mmap`) se si parte da uno `.zip` che già lo usa
  o se il cliente lo richiede (più manutenibile per chi lavora nella webapp); altrimenti **XSLT Mapping** (`.xsl`),
  standard, leggibile e generabile in modo affidabile.
- Il formato `.mmap` è XML proprietario e complesso: **modificare** un `.mmap` esistente è accettabile con cautela
  (mantenendo struttura, `lnks` verso XSD e funzioni); **crearne uno nuovo da zero va concordato** con l'utente.
- Sorgente e destinazione del mapping: XSD nella cartella `xsd/` (ricavati da EDMX/WSDL/tracciati), referenziati
  con path `src/main/resources/xsd/<file>.xsd`.
- Lookup di codici: Value Mapping (artefatto separato nel package – va segnalato) invece di tabelle cablate.
- Mapping parametrizzati: usare *parametri* del mapping / property di scambio, non valori cablati.

### 13.1 Usare le funzioni standard del Message Mapping (regola di manutenibilità)

L'editor di mapping della webapp mette a disposizione una libreria di **funzioni standard**. Chi manutiene il flusso
in produzione le vede graficamente, le testa con *Simulate* e le modifica senza toccare codice. Una regola sepolta in
uno script Groovy invece è invisibile nel mapping. Per modificarla serve uno sviluppatore, e il rischio di regressioni è più alto.

Categorie disponibili (pannello *Functions* del Mapping Expression):

| Categoria | Funzioni tipiche | Esempi d'uso nei nostri flussi |
|---|---|---|
| **Text** | `concat` (con *Delimiter String*), `substring`, `equals(string)`, `indexOf`, `lastIndexOf`, `compare`, `replaceString`, `length`, `startsWith`, `endsWith`, `toUpperCase`, `toLowerCase`, `trim` | prefissi (`F`+Supplier, `C`+Customer), `notes` (`DOC.`+documento+data+`DCA`), abi/cab da `BankNumber`, check digit dell'IBAN |
| **Boolean** | `if`, `ifWithoutElse`, `and`, `or`, `not`, `equals`, `notEquals`, `isNil` | regole condizionali, es. "solo se BankCountryKey = IT" |
| **Constants** | `constant`, `copyValue` | valori fissi (`00001`, `N`, `CO`, `DOC.`, `DCA`) |
| **Conversions** | `FixValues`, Value Mapping | transcodifiche (paymentType, Bank, rbn, company, financialItem) |
| **Date** | trasformazione formato data, confronto date, data corrente | `YYYY-MM-DDT00:00:00` → `YYYYMMDD` |
| **Arithmetic** | operazioni, `FormatNumber`, arrotondamenti | formattazione importi |
| **Node Functions** | `exists`, `createIf`, `mapWithDefault`, `removeContexts`, `collapseContexts`, `useOneAsMany`, `splitByValue`, `sort`, `getHeader`, `getProperty` | creazione condizionale dei nodi, default, accesso a header/property |
| **Statistic** | `count`, `sum`, `average`, `index` | totali e contatori |
| **Custom** | funzioni Groovy del flusso (es. `Dynamic Substring`) | solo se nessuna funzione standard basta |

**Regole:**
1. Ogni regola **a livello di campo** si implementa nel mapping con funzioni standard: concatenazioni, costanti,
   sottostringhe, condizioni, formati di data e numero, transcodifiche. Le funzioni Custom (UDF Groovy) si usano solo
   se nessuna combinazione leggibile di funzioni standard basta.
2. Gli script Groovy restano per ciò che il mapping non può fare: join tra risposte di chiamate diverse, costruzione
   dinamica di `$filter`, aggregazioni tra messaggi, post-processing JSON non coperto dai converter (es. numeri senza apici).
   Lo script deve consegnare al mapping **dati grezzi** (i campi SAP), non valori già trasformati.
3. **Formato XML delle funzioni nel `.mmap`.** Si può scrivere direttamente solo una funzione di cui c'è già un esempio
   reale in un `.mmap` esportato dal tenant: oggi `const`, `FixValues` e le UDF. Per ogni altra funzione chiedere
   all'utente di inserirla una volta nella webapp (anche su un campo qualsiasi), salvare, esportare lo zip, e copiarne
   il formato esatto, come previsto in §9.1. Il primo template utile: il `concat` di `chartOfAccounts` aggiunto
   dall'utente nel flusso Scadenzario.
4. Quando un campo "Corretto" usa uno script al posto di una funzione standard, **non** si rifattorizza di propria
   iniziativa. Lo si segnala come candidato nella consegna e si attende l'ok dell'utente.

**Stato del flusso Scadenzario (04/12/2026): funzioni standard quasi non usate.** Nel mapping ci sono solo `const`,
`FixValues` e la UDF `Dynamic Substring`. Il resto delle regole di campo sta negli script `Prepare open items` e
`Build JSON value array`. Candidati da spostare nel mapping, previa conferma dell'utente:

| Regola attuale (script) | Alternativa standard nel mapping |
|---|---|
| `notes` fornitore/cliente (`DOC.`+AccountingDocument+PostingDate[+`DCA`]) | `concat` + `constant` |
| abi/cab = `BankNumber` [1-5]/[6-10], ibanCheckDigit = IBAN [3-4] | `substring` (attenzione: va protetta con `length`/`if` se il valore può essere più corto) |
| campi bancari solo se `BankCountryKey` = IT, bic solo se ≠ IT | `equals(string)` + `ifWithoutElse` / `createIf` |
| date `YYYY-MM-DDT...` → `YYYYMMDD` (`formatDate`) | funzione Date di trasformazione formato |
| `Dynamic Substring` (UDF) per description/sourceDocumentNo | `substring` protetto con `length` + `if` |
| PaymentMethod/HouseBank omessi se vuoti, per non invocare FixValues | `exists`/`createIf` o `mapWithDefault` |

Lo spostamento richiede di cambiare l'XSD intermedio: lo script deve passare i campi SAP grezzi, per esempio `BankNumber`,
`IBAN`, `BankCountryKey`, `SWIFTCode` invece di `Abi`/`Cab`/`Iban`/`Bic`. Va fatto come un intervento dedicato, con un test completo.

---

## 14. Naming convention

| Oggetto | Convenzione | Esempio |
|---|---|---|
| ID iFlow | `<Env>.<Sorgente>_<Oggetto>_to_<Destinazione>` (allineato a quanto già in uso dal cliente) | `DEV.S4HCP_SupplierCustomerItems_to_DocFinance` |
| Nome file `.iflw` | descrittivo, senza spazi | `S4_Scadenzario_to_DocFinance.iflw` |
| Participant | nome del sistema | `S4HANA`, `DocFinance`, `Scheduler` |
| Message flow (adapter) | tipo/funzione | `OData_OpenItems`, `SFTP_Upload` |
| LIP | `LIP_<Verbo>_<Oggetto>` | `LIP_Get_BusinessPartners` |
| Step | Verbo + oggetto, in inglese | `Set Filter Properties`, `Map OpenItems to DocFinance` |
| Property di scambio | PascalCase | `CubeFilter`, `CompanyCode` |
| Header custom | `X-` o prefisso progetto solo se esce verso il sistema | – |
| Script | nome funzionale | `Build OData Filter.groovy` |
| Mapping | `MM_<Src>_to_<Tgt>` / `XSLT_<Src>_to_<Tgt>` | `MM_OpenItems_to_DocFinance` |
| Parametri | Title Case con spazi, prefisso sistema | `S4 Address`, `SFTP Credential` |

Se gli `.zip` del cliente usano una convenzione diversa, **prevale quella del cliente**.

---

## 15. Gestione degli errori e logging

- **Exception Subprocess** in ogni Integration Process con chiamate esterne: imposta un body d'errore leggibile
  (Content Modifier con `${exception.message}`, `${property.SAP_MessageProcessingLogID}`), eventuale notifica
  (Mail adapter / alert) se richiesta, e termina con **End Message** (risposta al chiamante) o **Error End**
  (messaggio in stato *Failed* nel monitoring) a seconda del requisito. Chiedere quale.
- Errori HTTP/OData dei receiver: leggere `CamelHttpResponseCode` e `${exception.message}`; con HTTP receiver
  valutare *Throw Exception on Failure*.
- Retry: preferire JMS / retry dell'adapter (OData `retryOnFailure`) invece di loop manuali.
- Runtime Configuration `log`: lasciare il default (*Info*) nel pacchetto; *Trace* si attiva solo a runtime
  per il debug. Niente step "Log payload" sempre attivi.
- `returnExceptionToSender` = `false` salvo flussi sincroni in cui il chiamante deve ricevere l'errore tecnico.
- **Notifica mail** (modello DEV.Caloni): nell'Exception Subprocess un Content Modifier prepara il corpo HTML
  (iFlow, Message ID, file, `${exception.message}`), un Send con Mail receiver invia (Server, From, To, Credential
  esternalizzati), poi si risponde **sempre** al chiamante (es. job S/4) con il JSON di errore.
- **Anti-duplicati con Data Store**: chiave di business del file (es. `NFRIT_<anno>_<numero>`), scrittura con
  `override = false` prima dell'invio al target. Vincolo della webapp: **scadenza ≥ 2 × giorni di alert**
  (es. alert 45, scadenza 90), altrimenti errore in salvataggio. Nella mail d'errore indicare come cancellare la voce
  (*Monitor → Manage Stores → Data Stores*) per rielaborare un file.

---

## 16. Sicurezza

- Credenziali solo come **alias** di Security Material (User Credentials, OAuth2 Client Credentials, Secure Parameter),
  esternalizzati. Mai password, token o chiavi nei file.
- Sender HTTPS: autenticazione **Role Based** con `{{User Role}}` (default `ESBMessaging.send`) o client certificate;
  `xsrfProtection` attivo se il chiamante è un browser.
- Receiver: HTTPS; Basic auth solo se l'API lo impone, preferire OAuth2 / certificato quando disponibile.
- SFTP: `Known Hosts` configurato sul tenant (segnalarlo); autenticazione a chiave se possibile.
- Nessun dato personale nei log o nelle Custom Header Properties oltre lo stretto necessario (GDPR).
- `allowedHeaderList` ristretto agli header realmente necessari.

---

## 17. Validazione prima della consegna (checklist)

Controlli da eseguire con script (Python con `-I`, o PowerShell) sulla cartella di build:

- [ ] Tutti gli XML (`.iflw`, `.propdef`, `.project`, `.xsd`, `.xsl`, `.mmap`, `.wsdl`, `.edmx`) sono ben formati.
- [ ] ID univoci nel `.iflw`.
- [ ] Ogni `sequenceFlow` ha `sourceRef`/`targetRef` esistenti; ogni nodo ha `incoming`/`outgoing` coerenti con i flow.
- [ ] Ogni elemento di flusso, participant, process ha un `BPMNShape`; ogni flow un `BPMNEdge`.
- [ ] Nessuno step isolato; ogni processo ha start ed end; ogni ramo di Router termina o si ricongiunge.
- [ ] Router: esattamente un ramo *Default*; condizioni con sintassi corretta (XML vs Non-XML).
- [ ] Ogni `{{param}}` nel `.iflw` è presente in `parameters.prop` **e** `parameters.propdef`, e viceversa.
- [ ] Ogni script/mapping/xsd referenziato esiste nel pacchetto con lo stesso nome (case-sensitive, spazi inclusi)
      e non ci sono file non referenziati.
- [ ] Script Groovy sintatticamente plausibili: controllo automatico di escape non validi nei literal (`"\|"`, `"\."`...)
      e parentesi bilanciate; nessuna variabile a livello radice usata nelle funzioni; se consentito, compilazione/test
      locale con `groovy-all-2.4.x` (vedi §12).
- [ ] `cmdVariantUri` presi dal catalogo §10 o da un esempio reale.
- [ ] **Controllo valori vuoti (§9.1)**: per ogni componente (process, subprocess, LIP, eventi, step, gateway, adapter)
      confrontare con uno script l'insieme delle `ifl:property` con il template reale della stessa versione:
      - stesse chiavi, nessuna mancante;
      - nessun `<value/>` dove il template ha un valore;
      - elencare in output tutte le proprietà vuote rimaste e giustificarle una per una
        (ammesse solo se vuote anche nel template).
- [ ] Nessun parametro esternalizzato con valore vuoto in `parameters.prop`.
- [ ] `MANIFEST.MF`: righe ≤ 72 byte, continuazioni con uno spazio, riga vuota finale, `Bundle-SymbolicName` = ID iFlow
      = `<name>` in `.project`.
- [ ] Encoding UTF-8 senza BOM per tutti i file.
- [ ] Nessuna credenziale, hostname di produzione o dato sensibile cablato.
- [ ] Simulazione mentale end-to-end con un payload d'esempio (anche via test locale degli script/XSLT se possibile).

---

## 18. Creazione dello `.zip`

- Le entry devono stare **alla radice** dello zip (`.project`, `metainfo.prop`, `META-INF/...`, `src/...`).
- Separatori di percorso **`/`**. Attenzione: `Compress-Archive` di Windows PowerShell 5.1 può scrivere `\`
  nei nomi delle entry → l'upload in CPI fallisce. Usare Python `zipfile` (o .NET `ZipArchive` con nomi espliciti):

```python
# python -I make_zip.py <build_dir> <out_zip>
import sys, os, zipfile
src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk(src):
        for f in files:
            p = os.path.join(root, f)
            z.write(p, os.path.relpath(p, src).replace(os.sep, '/'))
```
- Nome file: `<IFLOW_ID>.zip` nella cartella di lavoro. **Non sovrascrivere** zip esistenti forniti dall'utente:
  se il nome coincide, aggiungere un suffisso di versione (es. `_v1.0.1`) o chiedere.
- Dopo la creazione: rileggere l'elenco delle entry dello zip e verificarlo.
- Lo script di packaging e la cartella di build stanno fuori dalla cartella di lavoro (cartella temporanea).

---

## 19. Cosa consegnare in chat

1. Percorso dello `.zip` creato.
2. Schema del flusso (step in ordine, LIP, router e rami).
3. Tabella dei **parametri esternalizzati** da configurare (nome, default, significato).
4. **Prerequisiti sul tenant**: Security Material (alias), Known Hosts, Value Mapping, Script Collection,
   JMS queue, Number Range, ruoli utente, certificati – solo quelli necessari.
5. Script introdotti e motivo per cui non sono stati usati step standard.
6. Assunzioni fatte e punti aperti.
7. Per modifiche a uno zip esistente: elenco delle differenze e nuova `Bundle-Version`.
8. Istruzioni di import: *Package → Edit → Artifacts → Add → Integration Flow → Upload* → selezionare lo zip →
   *Configure* parametri → *Deploy*.

---

## 20. Errori da evitare (lezioni apprese)

Emersi da sviluppi precedenti e dall'analisi di flussi esistenti:
- **Regole di campo negli script invece che nelle funzioni standard del mapping** (osservazione dell'utente, 04/12/2026).
  Nel flusso Scadenzario concat, substring, condizioni e formati data sono nel Groovy, quindi non si vedono né si
  modificano dalla webapp, e questo rende più difficile la manutenzione in produzione. Applicare §13.1. Se il formato
  `.mmap` di una funzione non è noto, chiedere un template all'utente invece di ripiegare su uno script.
- **Script corrotti dalla shell** (04/12/2026): `key.split("\\|", 2)` scritto con un heredoc della shell è arrivato
  nel file come `"\|"` → errore di compilazione Groovy in CPI. Regole:
  - i file dello sviluppo (script, XSD, mapping, iflw) si scrivono **solo con lo strumento Write/Edit**, mai con
    heredoc/echo della shell;
  - negli script evitare regex ed escape quando non servono (es. coppie di chiavi come `List` invece di stringhe da splittare);
  - la validazione (§17) controlla automaticamente gli escape non validi nei literal Groovy e il bilanciamento delle parentesi.
- **Proprietà lasciate vuote dove la UI mostra un default** (vedi §9.1). Il flusso sembra corretto nell'editor ma
  non supera la validazione, e l'errore non si corregge dalla UI: si è dovuto duplicare e ricreare un intero
  subprocess. Scrivere sempre i valori espliciti come nel template reale.
- **Parametri spazzatura**: nomi come `a`, `3` o un URL usato come nome di parametro, residui di esternalizzazioni
  fatte per errore nella webapp. Vanno ripuliti.
- **Esternalizzazioni duplicate** dello stesso valore con nomi diversi per receiver diversi verso lo stesso sistema:
  usare un solo parametro condiviso (es. un unico `S4 Credential`) se il valore è lo stesso per costruzione.
- **Versioni adapter disallineate** tra receiver dello stesso tipo nello stesso flusso (es. OData 1.32.0 e 1.32.1):
  allineare alla più recente presente.
- **Filtri cablati nella query** (es. `CompanyCode ne 'GB10'`): se è una regola di business che può cambiare,
  esternalizzarla o spostarla in property/Value Mapping, previo accordo.
- **Log "All events" / Trace** lasciati attivi nel pacchetto.
- **Valori di parametro di un tenant specifico** (host, alias) lasciati come default in un pacchetto destinato ad altri
  ambienti: segnalarli sempre.
- **Adapter HTTP verso un'API SOAP** (12/2026): se l'API è SOAP si usa l'adapter SOAP con il WSDL nel pacchetto
  (`src/main/resources/wsdl/`), non HTTP con l'envelope costruito a mano da script. Lo script si limita, se serve,
  a qualificare la root con il namespace del servizio; envelope e SOAPAction li gestisce l'adapter.
- **WSDL scaricato dal communication arrangement** (12/2026): contiene WS-Policy/WSRM e il binding SOAP 1.2 →
  CPI lo rifiuta ("WSDL must not contain WSRM policies"). Pulirlo come da §22.2.
- **Request-Reply con adapter SAP RM** (12/2026): errore "... is not supported for the adapter". I protocolli
  asincroni (SAP RM) richiedono lo step **Send**.
- **Content Modifier con body costante e Source Type "Expression"** (12/2026): warning "Expression Text does not have
  any expression parameters". Per un body fisso (es. upload del body di test) usare tipo **Constant**.
- **Due varianti dello stesso flusso con lo stesso Address** del sender HTTPS (es. completo e `_copy`): non possono
  essere deployate insieme sul tenant. Segnalarlo e fare undeploy di una prima di deployare l'altra.
- **Warning generici della webapp** "Script may not pass XML/JSON to Message Mapping / SOAP receiver": compaiono sempre
  dopo uno script e sono innocui se lo script produce davvero XML/JSON. Non serve correggerli.

---

## 21. Scheda del progetto corrente (da compilare per ogni sviluppo)

> Compilare/aggiornare questa sezione all'avvio di ogni nuovo sviluppo, sulla base della chat e dei file forniti.

| Voce | Valore |
|---|---|
| Nome/ID iFlow | `DEV.S4HCP_SupplierCustomerItems_to_DocFinance_copy2` (sviluppo) e `DEV.S4HCP_SupplierCustomerItems_to_DocFinance` (stesso contenuto + invio SFTP) |
| Package di destinazione | quello del flusso `_copy` (da confermare) |
| Descrizione | Flusso 2 – Scadenzario e Partite Aperte (Fornitori/Clienti) da S/4HANA Public Cloud a DocFinance |
| Base di partenza (zip esistente / da zero) | `DEV.S4HCP_SupplierCustomerItems_to_DocFinance_copy.zip` (campi "Corretto" già validati: non toccare) |
| Trigger (Timer / HTTPS / SFTP / JMS / ...) | HTTPS (payload JSON con i tipi documento Supplier/Customer). Analisi: job giornaliero alle 7:00 → da decidere in futuro |
| Sistema sorgente + API/protocollo | S/4HANA: `API_OPLACCTGDOCITEMCUBE_SRV` (Cubo), `API_BUSINESS_PARTNER` (A_SupplierCompany/A_CustomerCompany, A_BusinessPartnerBank), CDS `YY1_CODICECUP_CDS` (YY1_CodiceCUP) – OData V2; `API_BILLINGDOCUMENT` (BillingDocument + `_Text`) – OData V4 |
| Sistema/i destinazione + API/protocollo | DocFinance via SFTP, file `NFSCA00F` → **non ancora collegato** (fuori perimetro per ora, decisione utente 04/12/2026) |
| Autenticazioni (alias) | `Credential S4` (S4HCP_CUSTOMIZING) per tutte le chiamate S/4 |
| Formato input / output | JSON → JSON `{"value":[...]}` |
| Regole di trasformazione (riferimento analisi) | Excel `Parametri Tracciati DocFinance v.2.xlsx`, sheet `2_Scadenziario (F)` e `(C)`, solo righe con colonna B = "Da aggiornare"; Standby da prevedere |
| Volumi e frequenza | Full load giornaliero |
| Gestione errori richiesta | Exception Subprocess esistente (risposta JSON di errore al chiamante) |
| Persistenza / delta | Nessuna (full load) |
| Parametri esternalizzati previsti | URL Path, User Role, S4 Address, S4 BP Address, S4 CUP Address, S4 Billing Address, Credential S4, Timeout S4 (+ SFTP Address, Credential Name, Directory, Timeout: usati solo nel flusso principale) |
| Prerequisiti sul tenant | Communication arrangement S/4 con accesso a `API_BUSINESS_PARTNER` incluso A_BusinessPartnerBank, alla CDS `YY1_CODICECUP_CDS` e a `API_BILLINGDOCUMENT` (campo custom `YY1_Agent1_BDH` abilitato) per l'utente di `Credential S4` |
| Domande aperte | Regole SP (note credito) e IN (insoluti) della .docx non implementate; adapter OData V4 da verificare nella webapp (template parziale `test_odata_v4.zip`) |
| Versione consegnata | `..._copy2` Bundle-Version 1.0.4 e flusso principale Bundle-Version 1.1.0 (17/12/2026): sourceDocumentDate da DocumentDate, Bank/rbn da tabella `HouseBank` in input, CUP fornitori (CDS), codice agente e CUP clienti (BillingDocument). Storico: `..._copy` 1.0.3 (notes clienti), 1.0.1/1.0.2 come `_copy_2` |

**Decisioni prese con l'utente (04/12/2026)**
- paymentType: solo la transcodifica della tabella Excel (FixValues, stessa configurazione di Bank/rbn).
- amount/countervalue: numeri JSON senza apici, segno SAP originario; exchangeRate resta com'è (Corretto).
- iban solo per BankCountryKey = IT; bic solo se diverso da IT.
- notes fornitore = `DOC.<AccountingDocument><PostingDate YYYYMMDD>`; notes cliente = `DOC.<AccountingDocument><PostingDate YYYYMMDD>DCA`
  (codice agente da accodare dopo `DCA` quando sarà nota la fonte).
- chartOfAccounts (`F`+Supplier / `C`+Customer, concat nel mapping): **sviluppato dall'utente** nella webapp, non toccare.
  Nei prossimi sviluppi partire dallo zip esportato dal tenant (che conterrà questa modifica), non dalla build locale.
- Coordinate bancarie: CashPlanningGroup invariato + LIP separato con chiamate a blocchi (30 coppie BP/banca) su A_BusinessPartnerBank.
- Bank/rbn: invariati (tabella da ampliare la prossima settimana).

**Decisioni prese con l'utente (17/12/2026) – `_copy2` e flusso principale**
- `_copy2` = `_copy` + modifiche sotto; il flusso principale ha lo stesso contenuto di `_copy2`, mantiene ID/nome/URL Path
  (`/dev/docFinance/S4HCP_OpenItems_to_DocFinance`) e aggiunge lo step `Send_DocFinance_SFTP` (SFTP 1.14.0) già esistente.
- sourceDocumentDate (F/C) = `DocumentDate` del Cubo (YYYYMMDD).
- Bank/rbn (F/C): niente più FixValues nel mapping; tabella `HouseBank` del payload di input
  (`houseBank`, `houseBankAccount`, `docFinBank`, `docFinRbn`) → property `HouseBankMap` (Read_DocTypes); match su
  HouseBank + HouseBankAccount, in mancanza prima riga con lo stesso HouseBank; nessuna corrispondenza = Bank/rbn assenti
  (contatore MPL `OpenItems_NoHouseBankMap`).
- CUPString F: CDS `YY1_CodiceCUP`, join CompanyCode/FiscalYear/AccountingDocument, `JrnlEntryCntrySpecificRef1` trim, 15 caratteri
  (LIP `Get_Supplier_CUP`, blocchi da 30 chiavi).
- notes C = `DOC.<AccountingDocument><PostingDate>DCA<YY1_Agent1_BDH>`; CUPString C = `LongText` con `LongTextID = CUP`, trim,
  15 caratteri; entrambi da `BillingDocument?$select=BillingDocument,YY1_Agent1_BDH&$expand=_Text` (LIP `Get_Customer_BillingDocs`,
  OData V4 1.23.1, blocchi da 50 BillingDocument), chiave `BillingDocument` del Cubo.

### File presenti nella cartella al momento della redazione
- `DEV.S4HCP_SupplierCustomerItems_to_DocFinance_copy.zip` – iFlow "Flusso 2 – Scadenzario e Partite Aperte
  (Fornitori/Clienti) da SAP S/4HANA Public Cloud a DocFinance": sender HTTPS, OData V2 verso
  `API_OPLACCTGDOCITEMCUBE_SRV` e `API_BUSINESS_PARTNER`, Message Mapping `MM_OpenItems_to_DocFinance`, 5 script Groovy,
  Splitter/Gather, LIP `Get_CashPlanningGroup_BP`, XML→JSON, Exception Subprocess. Il participant `DocFinance` è presente
  ma **senza adapter collegato** (nei parametri compaiono valori SFTP – `Address`, `Credential Name`, `Directory` – non
  referenziati da alcun adapter).
- `Parametri Tracciati DocFinance v.2.xlsx` – parametri e tracciati record DocFinance (da analizzare al primo sviluppo).

### Progetto DocFinance_JournalEntry_to_S4HCP (dicembre 2026)

| Voce | Valore |
|---|---|
| Nome/ID iFlow | `DEV.DocFinance_JournalEntry_to_S4HCP` (completo, con SFTP) e `DEV.DocFinance_JournalEntry_to_S4HCP_copy` (test, body nel Content Modifier `Upload_Test_Body_DocFinance_JSON`) |
| Descrizione | Flusso 3 – Movimenti DocFinance (file `NFRIT*`, JSON) → registrazioni contabili S/4HANA Public Cloud |
| Trigger | Job ABAP Cloud custom (`ZCL_JOB_DOCFIN_JOURNALENTRY`) ogni 30 minuti 8–18: GET senza body sull'endpoint HTTPS, via comm scenario `ZCS_DOCFINANCE` / outbound service `ZOS_JOURNALENTRY_DOCFIN_REST` |
| Sorgente | SFTP DocFinance (Poll Enrich), cartella `/SAP_DATA`, file spostato in `Backup/` dopo l'elaborazione |
| Destinazione | `JournalEntryBulkCreationRequest_In` (SOAP **asincrono**, comm arrangement SAP_COM_0002), adapter SOAP **SAP RM** + step **Send** |
| Regole di trasformazione | Excel sheet `3_Movimenti` e `3_Movimenti (Note API)`; graphical mapping + 2 Groovy minimi (preparazione documenti, namespace root) |
| Gestione errori | Exception Subprocess: mail HTML (modello DEV.Caloni) + risposta JSON di errore al job |
| Anti-duplicati | Data Store `DocFinance_NFRIT_JournalEntry`, chiave `NFRIT_<cgYear>_<cgRetNo>`, alert 45 / scadenza 90 giorni |
| Risposta al job | JSON `{"response":{"status","message","correlationid"}}`: `Success` (HTTP 200), `Info` (nessun file, HTTP 200), errore (HTTP ≠ 200) |
| Stato | Testato end-to-end dall'utente il 17/12/2026 (job → CPI → S/4, errori applicativi visibili lato S/4) |
| Nota zip nel repo | L'adapter SAP RM + Send è stato impostato nella webapp: al prossimo sviluppo partire dall'**export del tenant**, non dagli zip generati in precedenza (che hanno ancora SOAP 1.x + Request-Reply) |

---

## 22. Pattern consolidati: job ABAP → CPI e API SOAP asincrone di S/4HANA Public Cloud

### 22.1 Flusso schedulato da job S/4 (ABAP Cloud)

- Il job S/4 (Application Job, classe con `if_apj_rt_exec_object`) chiama CPI con **GET senza body** tramite
  communication arrangement (comm scenario + outbound service custom), e logga l'esito nell'Application Log.
- CPI risponde **sempre** con lo stesso JSON `{"response":{"status","message","correlationid"}}`:
  - `Success` + HTTP 200: elaborazione completata (per API asincrone = messaggio **accettato** da S/4);
  - `Info` + HTTP 200: nessun file da elaborare (normale con un job frequente, **non** è un errore);
  - errore + HTTP ≠ 200: errore tecnico, mail già inviata dall'Exception Subprocess.
- `correlationid` = `SAP_MessageProcessingLogID`, così dal log del job si arriva al messaggio in CPI.
- Variante `_copy` per i test: identica al flusso completo, ma al posto della lettura SFTP c'è un Content Modifier
  (body **Constant**) con il file d'esempio. Si lancia con lo stesso GET da Postman o dal ping del comm arrangement
  (anche il **ping** esegue davvero il flusso).

### 22.2 WSDL scaricato dal communication arrangement

Il WSDL di un servizio SOAP S/4HANA Cloud contiene WS-Policy/WSRM e due binding: CPI lo rifiuta.
Prima di inserirlo nel pacchetto (`src/main/resources/wsdl/`):
- rimuovere `wsp:UsingPolicy`, tutti i `wsp:Policy` e i `wsp:PolicyReference`;
- rimuovere il binding SOAP 1.2 (`<wsdl:binding name="binding_soap12">`) e il relativo `<wsdl:port>`;
- lasciare invariati types, messages, portType, il binding SOAP 1.1 e il service/port relativo;
- verificare che resti XML ben formato e che non ci siano più `wsp:` / `RMAssertion` / `soap12`.

### 22.3 API SOAP asincrone (es. `JournalEntryBulkCreationRequest_In`)

- Adapter **SOAP → Message Protocol SAP RM** collegato a uno step **Send** (non Request-Reply). Con SOAP 1.x S/4
  risponde 500: nel *SOAP Error Log* di S/4 compare
  "Plain SOAP: Reliable messaging (RM) configured, but no Message ID and no WSRM assertion provided".
  SAP RM aggiunge da solo il Message ID.
- Il body passato all'adapter è il solo contenuto del Body SOAP con la **root qualificata** dal namespace del servizio
  (es. `http://sap.com/xi/SAPSCORE/SFIN`) e i figli **non qualificati**. L'envelope lo crea l'adapter.
- Bulk: un solo messaggio con più `JournalEntryCreateRequest`, ciascuno con il proprio `MessageHeader/ID` univoco
  (concatenazione di campi di business). S/4 lo divide in sub-messaggi, uno per documento.
- Il 200/202 conferma solo l'**accettazione**. Gli errori applicativi (es. conto CoGe inesistente) si vedono in S/4:
  - app **SOAP Error Log** (e monitor dei messaggi SOAP), cercando per Transaction ID / data;
  - **Message Dashboard (AIF)** solo se l'utente è assegnato come recipient dell'interfaccia
    (app *Assign Recipients to Users*); senza assegnazione la dashboard resta vuota.
  Indicarlo nel messaggio di successo restituito al job e nelle istruzioni per l'AMS.
- In caso di errore CPI "Could not send Message … HTTP 500" il dettaglio non è nel log CPI (chiamata one-way):
  - riprodurre la chiamata con **SoapUI** (carica il WSDL e prepara il body) o Postman verso lo stesso endpoint;
  - la fault "Web service processing error … Transaction ID …" si cerca nel **SOAP Error Log** di S/4.
- Valori di test: usare conti/partner esistenti nel tenant (piano dei conti YCOA), altrimenti S/4 accetta il messaggio
  e l'errore compare solo nei log applicativi.
