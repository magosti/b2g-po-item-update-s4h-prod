# b2g-po-item-update-s4h-prod

iFlow SAP Integration Suite **PO Item Update for Prod** (`PO_Item_Update_for_Prod`, v1.1.0):
aggiorna in massa il campo custom `YY1_ODM_PDI` delle posizioni d'ordine d'acquisto S/4HANA Cloud
tramite **una sola chiamata OData V4 `$batch`** su `API_PURCHASEORDER_2`. Nessuno script Groovy.

- `PO Item Update for Prod.zip`: pacchetto da importare in Cloud Integration
- `iflow/`: sorgenti scompattati dello stesso pacchetto, per la review

## Flusso

```
Postman ──HTTPS──> Set_Input_Properties ─> Map_Rows_to_PO_Item_Batch (XSLT)
   ─> Set_CSRF_Fetch ─> Req_To_S4HANA_Fetch_CSRF_Token (HTTP GET, X-CSRF-Token: Fetch)
   ─> Set_Batch_Request ─> Req_To_S4HANA_PO_Item_Batch (HTTP POST {{S4 Address}}$batch)
   ─> Set_Result_Properties ─> Map_Batch_Response_to_Result (XSLT) ─> risposta a Postman
Exception Subprocess: Set_Error_Response (HTTP 500, text/plain con MPL ID ed errore)
```

1. Il body di testo viene salvato nella property `InputRows`.
2. `XSLT_Rows_to_PO_Item_Batch.xsl` produce il body multipart `$batch`, con **un change set per riga**:
   la documentazione SAP ammette un solo request per change set e un solo PO per change set.
   Ogni change set è
   `PATCH PurchaseOrderItem(PurchaseOrder='…',PurchaseOrderItem='…')` con body `{"YY1_ODM_PDI":"…"}`.
   - Le righe vuote vengono ignorate.
   - La posizione numerica viene completata a 5 cifre (`10` → `00010`). Il valore viene inviato **così com'è**, senza conversioni.
   - Le righe malformate **non vengono inviate** e compaiono nella risposta come `INVALID`; le altre righe vengono comunque elaborate. Una riga è valida se ha almeno 3 campi, PO di 1–10 caratteri, item di 1–5 caratteri e valore di massimo 12 caratteri.
   - Se nessuna riga è valida, il flusso termina con errore 500 senza chiamare S/4.
3. Un GET sulla service root recupera il token CSRF. Il cookie di sessione viene mantenuto con *HTTP Session Handling = On Exchange*.
4. Una POST unica su `$batch` con l'header `Prefer: odata.continue-on-error`. Così S/4 elabora tutti i change set anche se uno fallisce: un errore su una riga non blocca le altre.
5. `XSLT_Batch_Response_to_Result.xsl` restituisce a Postman un riepilogo e l'esito di ogni riga.

## Parametri esternalizzati (Configure)

| Parametro | Default | Note |
|---|---|---|
| Address | `/PO_Item_Update_for_Prod` | path dell'endpoint HTTPS |
| User Role | `ESBMessaging.send` | ruolo richiesto al chiamante |
| S4 Address | `https://my437735-api.s4hana.cloud.sap/sap/opu/odata4/sap/api_purchaseorder_2/srvd_a2x/sap/purchaseorder/0001/` | **deve terminare con `/`** |
| S4 Credential | `S4HCP_PO_Item_Update` | alias *User Credentials* in Security Material |
| S4 Timeout | `600000` | ms (vale per entrambe le chiamate HTTP) |
| S4 Target Field | `YY1_ODM_PDI` | campo di PurchaseOrderItem da aggiornare |
| Input Separator | `;` | separatore delle righe in input |

## Prerequisiti sul tenant / S4

- Una credenziale **User Credentials** con l'alias configurato in *S4 Credential* (utente di comunicazione S/4).
- Un communication arrangement S/4 per **SAP_COM_0053** (Purchase Order Integration, API_PURCHASEORDER_2), con il campo custom `YY1_ODM_PDI` abilitato per l'API (Custom Fields → *API* business context PO Item).

## Chiamata da Postman

- `POST https://<cpi-runtime-host>/http/PO_Item_Update_for_Prod`
- Auth: utente o client con ruolo `ESBMessaging.send` (consigliato OAuth2 client credentials con la service key del Process Integration Runtime).
- Header `Content-Type: text/plain`. Il CSRF del sender è disabilitato, quindi da Postman non serve alcun token.
- Body:

```
4800000008;00010;000004000020
4800000009;00010;000004000021
```

Esempio di risposta (con una terza riga `4800000010;00010` senza valore) (`text/plain`):

```
PO Item Update - result
Rows received: 3
Rows invalid (not sent): 1
Rows sent: 2
Rows updated: 1
Rows in error: 1

Row;PurchaseOrder;PurchaseOrderItem;YY1_ODM_PDI;HTTPStatus;Result;Message
1;4800000008;00010;000004000020;204;OK;
2;4800000009;00010;000004000021;400;ERROR;<messaggio S/4>
3;4800000010;00010;;;INVALID;Row not sent: wrong format (...)
```

Il codice HTTP verso Postman è 200 anche quando ci sono righe in errore: va letta la colonna `Result`.
Si ottiene 500 solo per errori tecnici (nessuna riga valida, autenticazione, CSRF, timeout).

## Note / punti da verificare al primo deploy

- Con circa 500 righe il `$batch` può impiegare qualche minuto: in caso di timeout aumenta *S4 Timeout* oppure dividi l'input.
- Non viene inviato `If-Match`: nell'EDMX non ci sono annotazioni ETag/`OptimisticConcurrency` e la documentazione non lo richiede. Se S/4 risponde `428 Precondition Required`, aggiungi l'header `If-Match: *` nella XSLT di richiesta.
- Le XSLT e il flusso non sono ancora stati eseguiti su un tenant CPI. Fai il primo test con poche righe, di cui una volutamente errata (es. PO inesistente) **in mezzo**: le righe successive devono risultare `OK`. Se invece risultano `NO RESPONSE`, S/4 non rispetta `continue-on-error` e conviene dividere l'input.
- Lo step XSLT Mapping e la riga *Delete* dei Content Modifier sono stati scritti a mano senza un export di riferimento. Se l'editor segnala qualcosa, basta riaprire e salvare lo step.
- Il log level è *All events*: per la produzione conviene ridurlo dopo i test.
