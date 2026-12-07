*&---------------------------------------------------------------------*
*& Include ZSD_CIM_STATUS_REPORT_CLS
*&---------------------------------------------------------------------*
*& Layering (each layer only knows the one below it, via interfaces):
*&
*&   LCL_REPORT              UI adapter: selection screen + events
*&     -> LCL_ALV_VIEW       Presentation (SALV)
*&     -> LCL_CIM_STATUS_SERVICE
*&                           Business rules (pure ABAP, unit tested)
*&          -> LIF_CIM_REPOSITORY    / LCL_CIM_REPOSITORY  (Open SQL)
*&          -> LIF_AUTHORITY_CHECKER / LCL_PLANT_AUTHORITY (AUTH-CHECK)
*&
*& Syntax level: ABAP 7.40 SP08 / 7.50 only (no CDS, no 7.51+ features).
*&---------------------------------------------------------------------*

*----------------------------------------------------------------------*
* Shared data model
*----------------------------------------------------------------------*
INTERFACE lif_cim_types.
  TYPES:
    " One commercial invoice line, joined with PO item/header and
    " material master in a single database round trip.
    BEGIN OF ty_s_invoice_line,
      ci_no    TYPE zsd_cil-ci_no,
      ci_lno   TYPE zsd_cil-ci_lno,
      ebeln    TYPE zsd_cil-ebeln,
      ebelp    TYPE zsd_cil-ebelp,
      matnr    TYPE zsd_cil-matnr,
      meins    TYPE zsd_cil-meins,
      zqty     TYPE zsd_cil-zqty,
      price    TYPE zsd_cil-price,
      werks    TYPE ekpo-werks,
      po_menge TYPE ekpo-menge,    " in order unit (EKPO-MEINS)
      umrez    TYPE ekpo-umrez,    " order unit -> base unit numerator
      umren    TYPE ekpo-umren,    " order unit -> base unit denominator
      lifnr    TYPE ekko-lifnr,
      waers    TYPE ekko-waers,
      mfrpn    TYPE mara-mfrpn,
    END OF ty_s_invoice_line,
    ty_t_invoice_line TYPE SORTED TABLE OF ty_s_invoice_line
                      WITH NON-UNIQUE KEY ci_no ci_lno,

    BEGIN OF ty_s_manifest,
      ci   TYPE zsd_manifest_l-ci,
      mbol TYPE zsd_manifest_l-mbol,
      hbol TYPE zsd_manifest_l-hbol,
    END OF ty_s_manifest,
    ty_t_manifest TYPE SORTED TABLE OF ty_s_manifest
                  WITH NON-UNIQUE KEY ci,

    " A CI line can have several transport records (partial receipts).
    BEGIN OF ty_s_transport,
      ci_no       TYPE zmm_tr_rec-ci_no,
      ci_lno      TYPE zmm_tr_rec-ci_lno,
      mblnr       TYPE zmm_tr_rec-mblnr,
      transportid TYPE zmm_tr_rec-transportid,
      price       TYPE zmm_tr_rec-price,
    END OF ty_s_transport,
    ty_t_transport TYPE SORTED TABLE OF ty_s_transport
                   WITH NON-UNIQUE KEY ci_no ci_lno mblnr,

    " Goods receipt lookup key: one material document for one PO item.
    BEGIN OF ty_s_gr_key,
      mblnr TYPE mseg-mblnr,
      ebeln TYPE mseg-ebeln,
      ebelp TYPE mseg-ebelp,
      matnr TYPE mseg-matnr,
    END OF ty_s_gr_key,
    ty_t_gr_key TYPE SORTED TABLE OF ty_s_gr_key
                WITH UNIQUE KEY mblnr ebeln ebelp matnr,

    " Net received quantity (base unit, reversals subtracted) per key.
    BEGIN OF ty_s_gr_qty,
      mblnr TYPE mseg-mblnr,
      ebeln TYPE mseg-ebeln,
      ebelp TYPE mseg-ebelp,
      matnr TYPE mseg-matnr,
      menge TYPE mseg-menge,
    END OF ty_s_gr_qty,
    ty_t_gr_qty TYPE HASHED TABLE OF ty_s_gr_qty
                WITH UNIQUE KEY mblnr ebeln ebelp matnr,

    BEGIN OF ty_s_output,
      ebeln           TYPE zsd_cil-ebeln,          " Purchase Order Number
      ebelp           TYPE zsd_cil-ebelp,          " PO Line Item
      matnr           TYPE zsd_cil-matnr,          " Material Number
      mfrpn           TYPE mara-mfrpn,             " Manufacturer Part Number
      lifnr           TYPE ekko-lifnr,             " Vendor Number
      mbol            TYPE zsd_manifest_l-mbol,    " Master Bill of Lading
      hbol            TYPE zsd_manifest_l-hbol,    " House Bill of Lading
      transportid     TYPE zmm_tr_rec-transportid, " Transport ID (first by MBLNR)
      ci_no           TYPE zsd_cil-ci_no,          " Invoice Number
      meins           TYPE zsd_cil-meins,          " Base Unit
      po_qty          TYPE ekpo-menge,             " PO QTY (base unit)
      rec_qty         TYPE mseg-menge,             " Received QTY (base unit, net)
      pend_rec_qty    TYPE ekpo-menge,             " Pending Received QTY
      waers           TYPE ekko-waers,             " Currency
      inv_val         TYPE ekpo-netwr,             " Invoice Value
      tot_inv_val_rec TYPE ekpo-netwr,             " Total Invoice Value Received
    END OF ty_s_output,
    ty_t_output TYPE STANDARD TABLE OF ty_s_output WITH EMPTY KEY.
ENDINTERFACE.

*----------------------------------------------------------------------*
* Application exception: carries a user text and a display severity
*----------------------------------------------------------------------*
CLASS lcx_cim_report DEFINITION FINAL INHERITING FROM cx_static_check.
  PUBLIC SECTION.
    CONSTANTS: BEGIN OF c_severity,
                 error   TYPE symsgty VALUE 'E',
                 warning TYPE symsgty VALUE 'W',
               END OF c_severity.

    DATA: message_text TYPE string  READ-ONLY,
          severity     TYPE symsgty READ-ONLY.

    METHODS:
      constructor
        IMPORTING
          im_text     TYPE csequence
          im_severity TYPE symsgty DEFAULT c_severity-error
          im_previous TYPE REF TO cx_root OPTIONAL,
      if_message~get_text REDEFINITION.
ENDCLASS.

*----------------------------------------------------------------------*
* Immutable selection value object (decouples logic from screen globals)
*----------------------------------------------------------------------*
CLASS lcl_selection DEFINITION FINAL.
  PUBLIC SECTION.
    TYPES: ty_r_matnr TYPE RANGE OF zsd_cil-matnr,
           ty_r_hbol  TYPE RANGE OF zsd_manifest_l-hbol.

    DATA: r_matnr TYPE ty_r_matnr READ-ONLY,
          r_hbol  TYPE ty_r_hbol  READ-ONLY,
          variant TYPE slis_vari  READ-ONLY.

    METHODS:
      constructor
        IMPORTING
          im_r_matnr TYPE ty_r_matnr OPTIONAL
          im_r_hbol  TYPE ty_r_hbol  OPTIONAL
          im_variant TYPE slis_vari  OPTIONAL,
      is_empty
        RETURNING VALUE(re_empty) TYPE abap_bool,
      validate
        RAISING lcx_cim_report.
ENDCLASS.

*----------------------------------------------------------------------*
* Ports (interfaces) - replaced by test doubles in ABAP Unit
*----------------------------------------------------------------------*
INTERFACE lif_cim_repository.
  METHODS:
    select_invoice_lines
      IMPORTING im_selection    TYPE REF TO lcl_selection
      RETURNING VALUE(re_lines) TYPE lif_cim_types=>ty_t_invoice_line,
    select_manifests
      IMPORTING im_selection        TYPE REF TO lcl_selection
                im_lines            TYPE lif_cim_types=>ty_t_invoice_line
      RETURNING VALUE(re_manifests) TYPE lif_cim_types=>ty_t_manifest,
    select_transport_records
      IMPORTING im_lines             TYPE lif_cim_types=>ty_t_invoice_line
      RETURNING VALUE(re_transports) TYPE lif_cim_types=>ty_t_transport,
    select_received_quantities
      IMPORTING im_keys              TYPE lif_cim_types=>ty_t_gr_key
      RETURNING VALUE(re_quantities) TYPE lif_cim_types=>ty_t_gr_qty.
ENDINTERFACE.

INTERFACE lif_authority_checker.
  METHODS is_plant_authorized
    IMPORTING im_werks             TYPE ekpo-werks
    RETURNING VALUE(re_authorized) TYPE abap_bool.
ENDINTERFACE.

*----------------------------------------------------------------------*
* Adapters (production implementations of the ports)
*----------------------------------------------------------------------*
CLASS lcl_cim_repository DEFINITION FINAL.
  PUBLIC SECTION.
    INTERFACES lif_cim_repository.

  PRIVATE SECTION.
    TYPES: BEGIN OF ty_s_mseg,
             mblnr TYPE mseg-mblnr,
             mjahr TYPE mseg-mjahr,
             zeile TYPE mseg-zeile,
             ebeln TYPE mseg-ebeln,
             ebelp TYPE mseg-ebelp,
             matnr TYPE mseg-matnr,
             shkzg TYPE mseg-shkzg,
             menge TYPE mseg-menge,
           END OF ty_s_mseg,
           ty_t_mseg TYPE STANDARD TABLE OF ty_s_mseg WITH EMPTY KEY.

    CONSTANTS c_shkzg_credit TYPE mseg-shkzg VALUE 'H'.
ENDCLASS.

CLASS lcl_plant_authority DEFINITION FINAL.
  PUBLIC SECTION.
    INTERFACES lif_authority_checker.

  PRIVATE SECTION.
    CONSTANTS c_actvt_display TYPE activ_auth VALUE '03'.
ENDCLASS.

*----------------------------------------------------------------------*
* Business service: selection in, report rows out. No SQL, no UI.
*----------------------------------------------------------------------*
CLASS lcl_cim_status_service DEFINITION FINAL.
  PUBLIC SECTION.
    METHODS:
      " Dependencies are injectable; production defaults are used if omitted
      constructor
        IMPORTING
          im_repository TYPE REF TO lif_cim_repository    OPTIONAL
          im_authority  TYPE REF TO lif_authority_checker OPTIONAL,
      get_status
        IMPORTING im_selection     TYPE REF TO lcl_selection
        RETURNING VALUE(re_output) TYPE lif_cim_types=>ty_t_output
        RAISING   lcx_cim_report.

  PRIVATE SECTION.
    DATA: rf_repository TYPE REF TO lif_cim_repository,
          rf_authority  TYPE REF TO lif_authority_checker.

    METHODS:
      remove_unauthorized_lines
        CHANGING ch_lines TYPE lif_cim_types=>ty_t_invoice_line,
      build_received_qty_keys
        IMPORTING im_lines       TYPE lif_cim_types=>ty_t_invoice_line
                  im_transports  TYPE lif_cim_types=>ty_t_transport
        RETURNING VALUE(re_keys) TYPE lif_cim_types=>ty_t_gr_key,
      build_output
        IMPORTING im_lines         TYPE lif_cim_types=>ty_t_invoice_line
                  im_manifests     TYPE lif_cim_types=>ty_t_manifest
                  im_transports    TYPE lif_cim_types=>ty_t_transport
                  im_quantities    TYPE lif_cim_types=>ty_t_gr_qty
        RETURNING VALUE(re_output) TYPE lif_cim_types=>ty_t_output,
      po_qty_in_base_unit
        IMPORTING im_line       TYPE lif_cim_types=>ty_s_invoice_line
        RETURNING VALUE(re_qty) TYPE ekpo-menge.
ENDCLASS.

*----------------------------------------------------------------------*
* Presentation: SALV full-screen list + layout variant services
*----------------------------------------------------------------------*
CLASS lcl_alv_view DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-METHODS:
      get_default_variant
        RETURNING VALUE(re_variant) TYPE slis_vari,
      select_variant
        IMPORTING im_current        TYPE slis_vari
        RETURNING VALUE(re_variant) TYPE slis_vari.

    METHODS display
      IMPORTING im_variant TYPE slis_vari
      CHANGING  ch_output  TYPE lif_cim_types=>ty_t_output
      RAISING   cx_salv_error.

  PRIVATE SECTION.
    TYPES: BEGIN OF ty_s_column_setting,
             name     TYPE lvc_fname,
             short    TYPE scrtext_s,
             medium   TYPE scrtext_m,
             long     TYPE scrtext_l,
             qty_ref  TYPE lvc_fname,
             curr_ref TYPE lvc_fname,
           END OF ty_s_column_setting,
           ty_t_column_setting TYPE STANDARD TABLE OF ty_s_column_setting WITH EMPTY KEY,
           ty_t_fname          TYPE STANDARD TABLE OF lvc_fname WITH EMPTY KEY.

    CLASS-METHODS get_layout_key
      RETURNING VALUE(re_key) TYPE salv_s_layout_key.

    METHODS:
      configure_layout
        IMPORTING im_alv     TYPE REF TO cl_salv_table
                  im_variant TYPE slis_vari,
      configure_display
        IMPORTING im_alv TYPE REF TO cl_salv_table,
      configure_columns
        IMPORTING im_columns TYPE REF TO cl_salv_columns_table
        RAISING   cx_salv_error.
ENDCLASS.

*----------------------------------------------------------------------*
* UI adapter: the only class that touches selection-screen globals
*----------------------------------------------------------------------*
CLASS lcl_report DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CLASS-METHODS:
      on_initialization,
      on_value_request_variant,
      on_selection_screen,
      on_start_of_selection.

  PRIVATE SECTION.
    CONSTANTS: BEGIN OF c_ucomm,
                 execute       TYPE syucomm VALUE 'ONLI',
                 execute_print TYPE syucomm VALUE 'PRIN',
                 background    TYPE syucomm VALUE 'SJOB',
               END OF c_ucomm.

    CLASS-METHODS create_selection
      RETURNING VALUE(re_selection) TYPE REF TO lcl_selection.
ENDCLASS.

*======================================================================*
* IMPLEMENTATIONS
*======================================================================*
CLASS lcx_cim_report IMPLEMENTATION.

  METHOD constructor.
    super->constructor( previous = im_previous ).
    message_text = im_text.
    severity     = im_severity.
  ENDMETHOD.

  METHOD if_message~get_text.
    result = message_text.
  ENDMETHOD.

ENDCLASS.

CLASS lcl_selection IMPLEMENTATION.

  METHOD constructor.
    r_matnr = im_r_matnr.
    r_hbol  = im_r_hbol.
    variant = im_variant.
  ENDMETHOD.

  METHOD is_empty.
    re_empty = xsdbool( r_matnr IS INITIAL AND r_hbol IS INITIAL ).
  ENDMETHOD.

  METHOD validate.
    " Guards against a full table scan of ZSD_CIL.
    IF is_empty( ) = abap_true.
      RAISE EXCEPTION TYPE lcx_cim_report
        EXPORTING
          im_text = 'Please enter either Material Number or House Bill of Lading.'(e01).
    ENDIF.
  ENDMETHOD.

ENDCLASS.

CLASS lcl_cim_repository IMPLEMENTATION.

  METHOD lif_cim_repository~select_invoice_lines.
    " One round trip: CI line + PO item + PO header + material master.
    " All joins are 1:1 on full primary keys, so no row multiplication.
    " LEFT OUTER keeps CI lines whose PO / material does not exist.
    DATA(t_r_matnr) = im_selection->r_matnr.
    DATA(t_r_hbol)  = im_selection->r_hbol.

    IF t_r_hbol IS INITIAL.
      " Material only (needs secondary index ZSD_CIL~MATNR)
      SELECT c~ci_no, c~ci_lno, c~ebeln, c~ebelp, c~matnr, c~meins,
             c~zqty, c~price,
             p~werks, p~menge AS po_menge, p~umrez, p~umren,
             k~lifnr, k~waers,
             m~mfrpn
        FROM zsd_cil AS c
          LEFT OUTER JOIN ekpo AS p ON  p~ebeln = c~ebeln
                                    AND p~ebelp = c~ebelp
          LEFT OUTER JOIN ekko AS k ON  k~ebeln = c~ebeln
          LEFT OUTER JOIN mara AS m ON  m~matnr = c~matnr
        WHERE c~matnr IN @t_r_matnr
        INTO CORRESPONDING FIELDS OF TABLE @re_lines.
    ELSE.
      " HBOL given (most selective): the semi-join subquery lets the
      " database resolve HBOL -> CI in one statement instead of
      " FOR ALL ENTRIES packets (needs secondary index ZSD_MANIFEST_L~HBOL).
      SELECT c~ci_no, c~ci_lno, c~ebeln, c~ebelp, c~matnr, c~meins,
             c~zqty, c~price,
             p~werks, p~menge AS po_menge, p~umrez, p~umren,
             k~lifnr, k~waers,
             m~mfrpn
        FROM zsd_cil AS c
          LEFT OUTER JOIN ekpo AS p ON  p~ebeln = c~ebeln
                                    AND p~ebelp = c~ebelp
          LEFT OUTER JOIN ekko AS k ON  k~ebeln = c~ebeln
          LEFT OUTER JOIN mara AS m ON  m~matnr = c~matnr
        WHERE c~matnr IN @t_r_matnr
          AND c~ci_no IN ( SELECT ci FROM zsd_manifest_l
                             WHERE hbol IN @t_r_hbol )
        INTO CORRESPONDING FIELDS OF TABLE @re_lines.
    ENDIF.
  ENDMETHOD.

  METHOD lif_cim_repository~select_manifests.
    TYPES: BEGIN OF ty_s_ci,
             ci TYPE zsd_manifest_l-ci,
           END OF ty_s_ci.
    DATA t_ci TYPE SORTED TABLE OF ty_s_ci WITH UNIQUE KEY ci.

    " Distinct CI numbers (duplicates are rejected by the unique key)
    LOOP AT im_lines ASSIGNING FIELD-SYMBOL(<w_line>) WHERE ci_no IS NOT INITIAL.
      INSERT VALUE #( ci = <w_line>-ci_no ) INTO TABLE t_ci.
    ENDLOOP.

    " Never run FOR ALL ENTRIES with an empty driver table
    IF t_ci IS INITIAL.
      RETURN.
    ENDIF.

    " Restrict to the entered HBOLs so the displayed MBOL/HBOL matches
    " the selection (empty range = no restriction).
    DATA(t_r_hbol) = im_selection->r_hbol.

    SELECT ci, mbol, hbol
      FROM zsd_manifest_l
      FOR ALL ENTRIES IN @t_ci
      WHERE ci   =  @t_ci-ci
        AND hbol IN @t_r_hbol
      INTO TABLE @re_manifests.
  ENDMETHOD.

  METHOD lif_cim_repository~select_transport_records.
    IF im_lines IS INITIAL.
      RETURN.
    ENDIF.

    " IM_LINES is unique on CI_NO/CI_LNO, so it is used directly as the
    " FAE driver (no extra key table). The implicit DISTINCT of FAE only
    " collapses identical rows; those never change the result because
    " each MBLNR is counted once per CI line in the service.
    SELECT ci_no, ci_lno, mblnr, transportid, price
      FROM zmm_tr_rec
      FOR ALL ENTRIES IN @im_lines
      WHERE ci_no  = @im_lines-ci_no
        AND ci_lno = @im_lines-ci_lno
      INTO TABLE @re_transports.
  ENDMETHOD.

  METHOD lif_cim_repository~select_received_quantities.
    DATA: t_mseg   TYPE ty_t_mseg,
          w_gr_qty TYPE lif_cim_types=>ty_s_gr_qty.

    IF im_keys IS INITIAL.
      RETURN.
    ENDIF.

    " MANDT+MBLNR is the leading part of MSEG~0. Filtering on the exact
    " PO item and material transfers only the lines we need. The full
    " primary key (MBLNR, MJAHR, ZEILE) is selected so the implicit
    " DISTINCT of FOR ALL ENTRIES cannot merge two different lines.
    " NOTE: ZMM_TR_REC holds no MJAHR, so an MBLNR that exists in two
    " fiscal years for the same PO item is counted in both.
    SELECT mblnr, mjahr, zeile, ebeln, ebelp, matnr, shkzg, menge
      FROM mseg
      FOR ALL ENTRIES IN @im_keys
      WHERE mblnr = @im_keys-mblnr
        AND ebeln = @im_keys-ebeln
        AND ebelp = @im_keys-ebelp
        AND matnr = @im_keys-matnr
      INTO TABLE @t_mseg.

    " Aggregate once into a hashed table: O(1) lookup in the service.
    " Credit lines (SHKZG = 'H', e.g. 102 reversal) are subtracted.
    LOOP AT t_mseg ASSIGNING FIELD-SYMBOL(<w_mseg>).
      w_gr_qty-mblnr = <w_mseg>-mblnr.
      w_gr_qty-ebeln = <w_mseg>-ebeln.
      w_gr_qty-ebelp = <w_mseg>-ebelp.
      w_gr_qty-matnr = <w_mseg>-matnr.
      IF <w_mseg>-shkzg = c_shkzg_credit.
        w_gr_qty-menge = 0 - <w_mseg>-menge.
      ELSE.
        w_gr_qty-menge = <w_mseg>-menge.
      ENDIF.
      COLLECT w_gr_qty INTO re_quantities.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.

CLASS lcl_plant_authority IMPLEMENTATION.

  METHOD lif_authority_checker~is_plant_authorized.
    " Align the authorization object with your security concept.
    AUTHORITY-CHECK OBJECT 'M_BEST_WRK'
      ID 'ACTVT' FIELD c_actvt_display
      ID 'WERKS' FIELD im_werks.
    re_authorized = xsdbool( sy-subrc = 0 ).
  ENDMETHOD.

ENDCLASS.

CLASS lcl_cim_status_service IMPLEMENTATION.

  METHOD constructor.
    IF im_repository IS BOUND.
      rf_repository = im_repository.
    ELSE.
      rf_repository = NEW lcl_cim_repository( ).
    ENDIF.

    IF im_authority IS BOUND.
      rf_authority = im_authority.
    ELSE.
      rf_authority = NEW lcl_plant_authority( ).
    ENDIF.
  ENDMETHOD.

  METHOD get_status.
    " Also covers SUBMIT / background runs where AT SELECTION-SCREEN
    " has no function code and the screen check is skipped.
    im_selection->validate( ).

    DATA(t_lines) = rf_repository->select_invoice_lines( im_selection ).
    IF t_lines IS INITIAL.
      RAISE EXCEPTION TYPE lcx_cim_report
        EXPORTING
          im_text     = 'No records found for the given selection criteria.'(w01)
          im_severity = lcx_cim_report=>c_severity-warning.
    ENDIF.

    " Filter as early as possible: every later read works on fewer keys
    remove_unauthorized_lines( CHANGING ch_lines = t_lines ).
    IF t_lines IS INITIAL.
      RAISE EXCEPTION TYPE lcx_cim_report
        EXPORTING
          im_text = 'No authorization to display the selected data.'(w02).
    ENDIF.

    DATA(t_transports) = rf_repository->select_transport_records( t_lines ).
    DATA(t_quantities) = rf_repository->select_received_quantities(
                           build_received_qty_keys( im_lines      = t_lines
                                                    im_transports = t_transports ) ).
    DATA(t_manifests)  = rf_repository->select_manifests( im_selection = im_selection
                                                          im_lines     = t_lines ).

    re_output = build_output( im_lines      = t_lines
                              im_manifests  = t_manifests
                              im_transports = t_transports
                              im_quantities = t_quantities ).
  ENDMETHOD.

  METHOD remove_unauthorized_lines.
    DATA: t_plants   TYPE SORTED TABLE OF ekpo-werks WITH UNIQUE KEY table_line,
          t_r_denied TYPE RANGE OF ekpo-werks.

    " One AUTHORITY-CHECK per distinct plant, not per line.
    " Lines without a PO item (no plant) are kept, as in version 1.
    LOOP AT ch_lines ASSIGNING FIELD-SYMBOL(<w_line>) WHERE werks IS NOT INITIAL.
      INSERT <w_line>-werks INTO TABLE t_plants.
    ENDLOOP.

    LOOP AT t_plants ASSIGNING FIELD-SYMBOL(<lv_werks>).
      IF rf_authority->is_plant_authorized( <lv_werks> ) = abap_false.
        APPEND VALUE #( sign = 'I' option = 'EQ' low = <lv_werks> ) TO t_r_denied.
      ENDIF.
    ENDLOOP.

    " Guard is mandatory: an empty range matches every line.
    IF t_r_denied IS NOT INITIAL.
      DELETE ch_lines WHERE werks IN t_r_denied.
    ENDIF.
  ENDMETHOD.

  METHOD build_received_qty_keys.
    LOOP AT im_lines ASSIGNING FIELD-SYMBOL(<w_line>) WHERE ebeln IS NOT INITIAL.
      " Sorted-key access: binary search on CI_NO/CI_LNO, no full scan
      LOOP AT im_transports ASSIGNING FIELD-SYMBOL(<w_transport>)
           WHERE ci_no  = <w_line>-ci_no
             AND ci_lno = <w_line>-ci_lno
             AND mblnr IS NOT INITIAL.
        " Unique sorted key: duplicates are rejected (sy-subrc = 4)
        INSERT VALUE #( mblnr = <w_transport>-mblnr
                        ebeln = <w_line>-ebeln
                        ebelp = <w_line>-ebelp
                        matnr = <w_line>-matnr ) INTO TABLE re_keys.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD build_output.
    DATA: w_output     TYPE lif_cim_types=>ty_s_output,
          lv_last_mblnr TYPE mseg-mblnr.

    LOOP AT im_lines ASSIGNING FIELD-SYMBOL(<w_line>).
      w_output = VALUE #( ebeln   = <w_line>-ebeln
                          ebelp   = <w_line>-ebelp
                          matnr   = <w_line>-matnr
                          mfrpn   = <w_line>-mfrpn
                          lifnr   = <w_line>-lifnr
                          ci_no   = <w_line>-ci_no
                          meins   = <w_line>-meins
                          waers   = <w_line>-waers   " replace if ZSD_CIL holds its own currency
                          po_qty  = po_qty_in_base_unit( <w_line> )
                          inv_val = <w_line>-zqty * <w_line>-price ).

      " Sorted key read: first manifest line of this CI
      READ TABLE im_manifests ASSIGNING FIELD-SYMBOL(<w_manifest>)
        WITH TABLE KEY ci = <w_line>-ci_no.
      IF sy-subrc = 0.
        w_output-mbol = <w_manifest>-mbol.
        w_output-hbol = <w_manifest>-hbol.
      ENDIF.

      " Transport records of this CI line, ordered by MBLNR. Repeated
      " MBLNRs are adjacent, so a single compare replaces a 'done' set.
      CLEAR lv_last_mblnr.
      LOOP AT im_transports ASSIGNING FIELD-SYMBOL(<w_transport>)
           WHERE ci_no  = <w_line>-ci_no
             AND ci_lno = <w_line>-ci_lno.
        IF w_output-transportid IS INITIAL.
          w_output-transportid = <w_transport>-transportid.
        ENDIF.

        IF <w_transport>-mblnr IS INITIAL OR <w_transport>-mblnr = lv_last_mblnr.
          CONTINUE.
        ENDIF.
        lv_last_mblnr = <w_transport>-mblnr.

        " Hashed key read: O(1)
        READ TABLE im_quantities ASSIGNING FIELD-SYMBOL(<w_quantity>)
          WITH TABLE KEY mblnr = <w_transport>-mblnr
                         ebeln = <w_line>-ebeln
                         ebelp = <w_line>-ebelp
                         matnr = <w_line>-matnr.
        IF sy-subrc = 0.
          w_output-rec_qty         = w_output-rec_qty + <w_quantity>-menge.
          w_output-tot_inv_val_rec = w_output-tot_inv_val_rec
                                   + <w_transport>-price * <w_quantity>-menge.
        ENDIF.
      ENDLOOP.

      " NOTE: if one PO item is split over several CI lines, pending is
      " computed against the full PO quantity per CI line - confirm rule.
      w_output-pend_rec_qty = w_output-po_qty - w_output-rec_qty.

      APPEND w_output TO re_output.
    ENDLOOP.
  ENDMETHOD.

  METHOD po_qty_in_base_unit.
    " EKPO-MENGE is in order unit; MSEG-MENGE is in base unit.
    re_qty = COND #( WHEN im_line-umren <> 0
                     THEN im_line-po_menge * im_line-umrez / im_line-umren
                     ELSE im_line-po_menge ).
  ENDMETHOD.

ENDCLASS.

CLASS lcl_alv_view IMPLEMENTATION.

  METHOD get_default_variant.
    DATA(st_layout) = cl_salv_layout_service=>get_default_layout(
                        s_key    = get_layout_key( )
                        restrict = if_salv_c_layout=>restrict_none ).
    re_variant = st_layout-layout.
  ENDMETHOD.

  METHOD select_variant.
    DATA(st_layout) = cl_salv_layout_service=>f4_layouts(
                        s_key    = get_layout_key( )
                        restrict = if_salv_c_layout=>restrict_none ).
    " F4 cancelled: keep what the user had
    re_variant = COND #( WHEN st_layout-layout IS NOT INITIAL
                         THEN st_layout-layout
                         ELSE im_current ).
  ENDMETHOD.

  METHOD get_layout_key.
    re_key-report = sy-repid.
  ENDMETHOD.

  METHOD display.
    DATA rf_alv TYPE REF TO cl_salv_table.

    cl_salv_table=>factory(
      IMPORTING
        r_salv_table = rf_alv
      CHANGING
        t_table      = ch_output ).

    " Standard functions: export, filter, sort, totals, layout
    rf_alv->get_functions( )->set_all( abap_true ).

    configure_layout( im_alv = rf_alv im_variant = im_variant ).
    configure_display( rf_alv ).
    configure_columns( rf_alv->get_columns( ) ).

    rf_alv->display( ).
  ENDMETHOD.

  METHOD configure_layout.
    DATA(rf_layout) = im_alv->get_layout( ).
    rf_layout->set_key( get_layout_key( ) ).
    rf_layout->set_save_restriction( if_salv_c_layout=>restrict_none ).
    rf_layout->set_default( abap_true ).
    IF im_variant IS NOT INITIAL.
      rf_layout->set_initial_layout( im_variant ).
    ENDIF.
  ENDMETHOD.

  METHOD configure_display.
    DATA(rf_display) = im_alv->get_display_settings( ).
    rf_display->set_striped_pattern( abap_true ).
    rf_display->set_list_header( CONV #( 'Commercial Invoice Manifest Status Report'(t01) ) ).
  ENDMETHOD.

  METHOD configure_columns.
    " Table-driven column texts and unit / currency references
    " (reference fields give correct decimals per unit and currency).
    DATA(t_settings) = VALUE ty_t_column_setting(
      ( name = 'PO_QTY'          short = 'PO Qty'(c01)     medium = 'PO Quantity'(c02)
        long = 'Purchase Order QTY'(c03)           qty_ref  = 'MEINS' )
      ( name = 'REC_QTY'         short = 'Rec. Qty'(c04)   medium = 'Received QTY'(c05)
        long = 'Received QTY'(c06)                 qty_ref  = 'MEINS' )
      ( name = 'PEND_REC_QTY'    short = 'Pend. Qty'(c07)  medium = 'Pending Rec QTY'(c08)
        long = 'Pending Received QTY'(c09)         qty_ref  = 'MEINS' )
      ( name = 'INV_VAL'         short = 'Inv. Val'(c10)   medium = 'Invoice Value'(c11)
        long = 'Invoice Value'(c12)                curr_ref = 'WAERS' )
      ( name = 'TOT_INV_VAL_REC' short = 'Tot InvRec'(c13) medium = 'Tot Inv Val Rec'(c14)
        long = 'Total Invoice Value Received'(c15) curr_ref = 'WAERS' ) ).

    DATA(t_key_columns) = VALUE ty_t_fname( ( 'EBELN' ) ( 'EBELP' ) ).

    im_columns->set_optimize( abap_true ).

    LOOP AT t_settings ASSIGNING FIELD-SYMBOL(<w_setting>).
      DATA(rf_column) = im_columns->get_column( <w_setting>-name ).
      rf_column->set_short_text( <w_setting>-short ).
      rf_column->set_medium_text( <w_setting>-medium ).
      rf_column->set_long_text( <w_setting>-long ).
      IF <w_setting>-qty_ref IS NOT INITIAL.
        rf_column->set_quantity_column( <w_setting>-qty_ref ).
      ENDIF.
      IF <w_setting>-curr_ref IS NOT INITIAL.
        rf_column->set_currency_column( <w_setting>-curr_ref ).
      ENDIF.
    ENDLOOP.

    " PO / item as fixed key columns while scrolling horizontally
    LOOP AT t_key_columns ASSIGNING FIELD-SYMBOL(<lv_key_column>).
      CAST cl_salv_column_table( im_columns->get_column( <lv_key_column> ) )->set_key( abap_true ).
    ENDLOOP.
    im_columns->set_key_fixation( abap_true ).
  ENDMETHOD.

ENDCLASS.

CLASS lcl_report IMPLEMENTATION.

  METHOD on_initialization.
    p_vari = lcl_alv_view=>get_default_variant( ).
  ENDMETHOD.

  METHOD on_value_request_variant.
    p_vari = lcl_alv_view=>select_variant( p_vari ).
  ENDMETHOD.

  METHOD on_selection_screen.
    " Validate only on Execute / Execute+Print / Background job,
    " not on every Enter or variant load.
    IF sscrfields-ucomm <> c_ucomm-execute       AND
       sscrfields-ucomm <> c_ucomm-execute_print AND
       sscrfields-ucomm <> c_ucomm-background.
      RETURN.
    ENDIF.

    TRY.
        create_selection( )->validate( ).
      CATCH lcx_cim_report INTO DATA(rf_error).
        " Type E keeps the user on the selection screen
        MESSAGE rf_error TYPE 'E'.
    ENDTRY.
  ENDMETHOD.

  METHOD on_start_of_selection.
    DATA(rf_selection) = create_selection( ).

    TRY.
        DATA(t_output) = NEW lcl_cim_status_service( )->get_status( rf_selection ).
        NEW lcl_alv_view( )->display( EXPORTING im_variant = rf_selection->variant
                                      CHANGING  ch_output  = t_output ).

      " Type E in START-OF-SELECTION would end the program; S + DISPLAY
      " LIKE returns to the selection screen (and logs in background).
      CATCH lcx_cim_report INTO DATA(rf_report_error).
        MESSAGE rf_report_error TYPE 'S' DISPLAY LIKE rf_report_error->severity.
      CATCH cx_salv_error INTO DATA(rf_salv_error).
        MESSAGE rf_salv_error TYPE 'S' DISPLAY LIKE 'E'.
    ENDTRY.
  ENDMETHOD.

  METHOD create_selection.
    " [] addresses the body of the SELECT-OPTIONS (header-line tables)
    re_selection = NEW #( im_r_matnr = so_matnr[]
                          im_r_hbol  = so_hbol[]
                          im_variant = p_vari ).
  ENDMETHOD.

ENDCLASS.
