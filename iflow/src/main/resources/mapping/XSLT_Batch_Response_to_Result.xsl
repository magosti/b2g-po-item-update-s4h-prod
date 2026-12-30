<?xml version="1.0" encoding="UTF-8"?>
<!--
  PO Item Update for Prod - builds the response returned to the caller (text, one line per input row).
  Input : exchange property BatchResponse  = multipart/mixed response of the S/4HANA $batch call
          exchange property InputRows      = original request text (same parsing as XSLT_Rows_to_PO_Item_Batch)
          exchange properties InputSeparator, TargetField
  Output: summary (sent / updated / failed) + one line per row with the HTTP status of its change set
          and the S/4HANA error message. Change set responses are returned in the same order as the requests.
-->
<xsl:stylesheet version="2.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema"
    xmlns:po="urn:local:po-item-update"
    exclude-result-prefixes="xs po">

    <xsl:output method="text" encoding="UTF-8"/>

    <xsl:param name="BatchResponse" select="''"/>
    <xsl:param name="InputRows" select="''"/>
    <xsl:param name="InputSeparator" select="';'"/>
    <xsl:param name="TargetField" select="'YY1_ODM_PDI'"/>

    <xsl:variable name="NL" select="'&#13;&#10;'"/>
    <xsl:variable name="Separator" select="if (string($InputSeparator) = '') then ';' else string($InputSeparator)"/>
    <xsl:variable name="SeparatorRegex" select="po:regex($Separator)"/>
    <xsl:variable name="Rows" select="tokenize(string($InputRows), '\r?\n')[normalize-space(.) != '']"/>

    <!-- The batch response body starts with the boundary delimiter (two dashes + boundary) -->
    <xsl:variable name="FirstLine" select="normalize-space(tokenize(string($BatchResponse), '\r?\n')[normalize-space(.) != ''][1])"/>
    <xsl:variable name="Boundary" select="if (starts-with($FirstLine, '--')) then substring($FirstLine, 3) else ''"/>
    <xsl:variable name="Parts" select="if ($Boundary != '')
        then tokenize(string($BatchResponse), concat('--', po:regex($Boundary)))[not(matches(., '^\s*(--)?\s*$'))]
        else ()"/>
    <xsl:variable name="Statuses" select="for $p in $Parts return substring(substring-after($p, 'HTTP/1.1 '), 1, 3)"/>
    <xsl:variable name="OkCount" select="count($Statuses[starts-with(., '2')])"/>
    <xsl:variable name="ValidRows" select="$Rows[po:isValid(., $SeparatorRegex)]"/>

    <xsl:template match="/">
        <xsl:value-of select="concat(
            'PO Item Update - result', $NL,
            'Rows received: ', count($Rows), $NL,
            'Rows invalid (not sent): ', count($Rows) - count($ValidRows), $NL,
            'Rows sent: ', count($ValidRows), $NL,
            'Rows updated: ', $OkCount, $NL,
            'Rows in error: ', count($ValidRows) - $OkCount, $NL)"/>
        <xsl:if test="count($Parts) != count($ValidRows)">
            <xsl:value-of select="concat('WARNING: ', count($Parts), ' change set responses received for ', count($ValidRows), ' rows sent.', $NL)"/>
        </xsl:if>
        <xsl:value-of select="concat($NL, 'Row;PurchaseOrder;PurchaseOrderItem;', $TargetField, ';HTTPStatus;Result;Message', $NL)"/>
        <xsl:for-each select="$Rows">
            <xsl:variable name="i" select="position()"/>
            <xsl:variable name="Fields" select="po:fields(., $SeparatorRegex)"/>
            <xsl:variable name="Valid" select="po:isValid(., $SeparatorRegex)"/>
            <!-- Change set responses come back in request order; only valid rows were sent -->
            <xsl:variable name="k" select="count($Rows[position() le $i][po:isValid(., $SeparatorRegex)])"/>
            <xsl:variable name="Part" select="if ($Valid) then string($Parts[$k]) else ''"/>
            <xsl:variable name="Status" select="if ($Valid) then string($Statuses[$k]) else ''"/>
            <xsl:variable name="Result" select="if (not($Valid)) then 'INVALID' else if ($Status = '') then 'NO RESPONSE' else if (starts-with($Status, '2')) then 'OK' else 'ERROR'"/>
            <xsl:variable name="Message" select="if ($Result = 'INVALID') then 'Row not sent: wrong format (expected 3 fields PurchaseOrder/PurchaseOrderItem/NewValue, max length 10/5/12)' else if ($Result = 'ERROR') then po:clean(substring-before(substring-after($Part, '&quot;message&quot;:&quot;'), '&quot;')) else ''"/>
            <xsl:value-of select="concat($i, ';', $Fields[1], ';', $Fields[2], ';', $Fields[3], ';', $Status, ';', $Result, ';', $Message, $NL)"/>
        </xsl:for-each>
        <xsl:if test="empty($Parts)">
            <xsl:value-of select="concat($NL, 'S/4HANA $batch response could not be interpreted. Raw response:', $NL, $BatchResponse, $NL)"/>
        </xsl:if>
    </xsl:template>

    <!-- Same row parsing as XSLT_Rows_to_PO_Item_Batch -->
    <xsl:function name="po:fields" as="xs:string*">
        <xsl:param name="row" as="xs:string"/>
        <xsl:param name="sepRegex" as="xs:string"/>
        <xsl:variable name="f" select="for $x in tokenize($row, $sepRegex) return normalize-space($x)"/>
        <xsl:variable name="item" select="string($f[2])"/>
        <xsl:sequence select="(
            string($f[1]),
            if (matches($item, '^[0-9]{1,5}$')) then format-number(xs:integer($item), '00000') else $item,
            string($f[3]))"/>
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

    <xsl:function name="po:regex" as="xs:string">
        <xsl:param name="v" as="xs:string"/>
        <xsl:sequence select="replace($v, '([\\\.\|\^\$\*\+\?\(\)\[\]\{\}\-])', '\\$1')"/>
    </xsl:function>

    <xsl:function name="po:clean" as="xs:string">
        <xsl:param name="v" as="xs:string"/>
        <xsl:sequence select="normalize-space(translate($v, ';&#13;&#10;', ',  '))"/>
    </xsl:function>

</xsl:stylesheet>
