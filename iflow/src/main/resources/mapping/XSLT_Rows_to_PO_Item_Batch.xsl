<?xml version="1.0" encoding="UTF-8"?>
<!--
  PO Item Update for Prod - builds the OData V4 $batch request body (multipart/mixed).
  Input : exchange property InputRows     = request text, one row per line: PurchaseOrder;PurchaseOrderItem;NewValue
          exchange property InputSeparator = field separator (default ";")
          exchange property TargetField    = PurchaseOrderItem field to update (default YY1_ODM_PDI)
  Output: $batch body with ONE change set per row
          (API_PURCHASEORDER_2 constraint: only one request and one purchase order per change set).
  A row with a wrong format stops the flow (Exception Subprocess) before any update is sent to S/4HANA.
-->
<xsl:stylesheet version="2.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema"
    xmlns:po="urn:local:po-item-update"
    exclude-result-prefixes="xs po">

    <xsl:output method="text" encoding="UTF-8"/>

    <xsl:param name="InputRows" select="''"/>
    <xsl:param name="InputSeparator" select="';'"/>
    <xsl:param name="TargetField" select="'YY1_ODM_PDI'"/>

    <!-- Must match the boundary of the Content-Type header set in step "Set_Batch_Request" -->
    <xsl:variable name="BatchBoundary" select="'batch_POItemUpdate'"/>
    <xsl:variable name="CRLF" select="'&#13;&#10;'"/>
    <xsl:variable name="Separator" select="if (string($InputSeparator) = '') then ';' else string($InputSeparator)"/>
    <xsl:variable name="SeparatorRegex" select="replace($Separator, '([\\\.\|\^\$\*\+\?\(\)\[\]\{\}\-])', '\\$1')"/>
    <xsl:variable name="Rows" select="tokenize(string($InputRows), '\r?\n')[normalize-space(.) != '']"/>

    <xsl:template match="/">
        <xsl:if test="empty($Rows)">
            <xsl:message terminate="yes">PO Item Update: no rows found in the request body (expected PurchaseOrder;PurchaseOrderItem;NewValue).</xsl:message>
        </xsl:if>
        <xsl:for-each select="$Rows">
            <xsl:variable name="RowNo" select="position()"/>
            <xsl:variable name="Fields" select="po:fields(., $SeparatorRegex)"/>
            <xsl:if test="not(po:isValid(., $SeparatorRegex))">
                <xsl:message terminate="yes" select="concat('PO Item Update: row ', $RowNo, ' is not valid (expected PurchaseOrder', $Separator, 'PurchaseOrderItem', $Separator, 'NewValue, max length 10/5/12): ', normalize-space(.))"/>
            </xsl:if>
            <xsl:variable name="ChangeSet" select="concat('changeset_', $RowNo)"/>
            <xsl:value-of select="concat(
                '--', $BatchBoundary, $CRLF,
                'Content-Type: multipart/mixed; boundary=', $ChangeSet, $CRLF,
                $CRLF,
                '--', $ChangeSet, $CRLF,
                'Content-Type: application/http', $CRLF,
                'Content-Transfer-Encoding: binary', $CRLF,
                'Content-ID: ', $RowNo, $CRLF,
                $CRLF,
                'PATCH PurchaseOrderItem(PurchaseOrder=''', po:key($Fields[1]), ''',PurchaseOrderItem=''', po:key($Fields[2]), ''') HTTP/1.1', $CRLF,
                'Content-Type: application/json', $CRLF,
                'Accept: application/json', $CRLF,
                $CRLF,
                '{&quot;', $TargetField, '&quot;:&quot;', po:json($Fields[3]), '&quot;}', $CRLF,
                '--', $ChangeSet, '--', $CRLF)"/>
        </xsl:for-each>
        <xsl:value-of select="concat('--', $BatchBoundary, '--', $CRLF)"/>
    </xsl:template>

    <!-- Returns (PurchaseOrder, PurchaseOrderItem padded to 5 digits, NewValue upper case) -->
    <xsl:function name="po:fields" as="xs:string*">
        <xsl:param name="row" as="xs:string"/>
        <xsl:param name="sepRegex" as="xs:string"/>
        <xsl:variable name="f" select="for $x in tokenize($row, $sepRegex) return normalize-space($x)"/>
        <xsl:variable name="item" select="string($f[2])"/>
        <xsl:sequence select="(
            string($f[1]),
            if (matches($item, '^[0-9]{1,5}$')) then format-number(xs:integer($item), '00000') else $item,
            upper-case(string($f[3])))"/>
    </xsl:function>

    <xsl:function name="po:isValid" as="xs:boolean">
        <xsl:param name="row" as="xs:string"/>
        <xsl:param name="sepRegex" as="xs:string"/>
        <xsl:variable name="f" select="po:fields($row, $sepRegex)"/>
        <xsl:sequence select="count(tokenize($row, $sepRegex)) ge 3
            and $f[1] != '' and string-length($f[1]) le 10
            and $f[2] != '' and string-length($f[2]) le 5
            and string-length($f[3]) le 12"/>
    </xsl:function>

    <!-- OData string key literal: double the single quotes, then URL-encode -->
    <xsl:function name="po:key" as="xs:string">
        <xsl:param name="v" as="xs:string"/>
        <xsl:sequence select="encode-for-uri(replace($v, '''', ''''''))"/>
    </xsl:function>

    <!-- JSON string escaping for backslash and double quote -->
    <xsl:function name="po:json" as="xs:string">
        <xsl:param name="v" as="xs:string"/>
        <xsl:sequence select="replace(replace($v, '\\', '\\\\'), '&quot;', '\\&quot;')"/>
    </xsl:function>

</xsl:stylesheet>
