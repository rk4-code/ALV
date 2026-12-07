*&---------------------------------------------------------------------*
*& Include ZSD_CIM_STATUS_REPORT_CLS
*&---------------------------------------------------------------------*

CLASS lcl_cim_status_report DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_output,
             ebeln           TYPE zsd_cil-ebeln,          " Purchase Order Number
             ebelp           TYPE zsd_cil-ebelp,          " PO Line Item
             matnr           TYPE zsd_cil-matnr,          " Material Number
             mfrpn           TYPE mara-mfrpn,             " Manufacturer Part Number
             lifnr           TYPE ekko-lifnr,             " Vendor Number
             mbol            TYPE zsd_manifest_l-mbol,    " Master Bill of Lading
             hbol            TYPE zsd_manifest_l-hbol,    " House Bill of Lading
             transportid     TYPE zmm_tr_rec-transportid, " Transport ID (first record)
             ci_no           TYPE zsd_cil-ci_no,          " Invoice Number
             meins           TYPE zsd_cil-meins,          " Base Unit
             po_qty          TYPE ekpo-menge,             " PO QTY (in base unit)
             rec_qty         TYPE mseg-menge,             " Received QTY (base unit, net of reversals)
             pend_rec_qty    TYPE ekpo-menge,             " Pending Received QTY
             waers           TYPE ekko-waers,             " Currency
             inv_val         TYPE ekpo-netwr,             " Invoice Value
             tot_inv_val_rec TYPE ekpo-netwr,             " Total Invoice Value Received
           END OF ty_output,
           ty_t_output TYPE STANDARD TABLE OF ty_output WITH EMPTY KEY.

    CLASS-METHODS:
      get_instance
        RETURNING VALUE(re_instance) TYPE REF TO lcl_cim_status_report.

    METHODS:
      set_default_layout,
      f4_layout,
      validate_selection,
      run.

  PRIVATE SECTION.
    CLASS-DATA:
      rf_instance TYPE REF TO lcl_cim_status_report.

    " Lightweight key structures strictly for FOR ALL ENTRIES
    TYPES: BEGIN OF ty_ci_key,
             ci TYPE zsd_manifest_l-ci,
           END OF ty_ci_key,
           ty_t_ci_key TYPE STANDARD TABLE OF ty_ci_key WITH EMPTY KEY,

           BEGIN OF ty_ebeln_key,
             ebeln TYPE ekko-ebeln,
           END OF ty_ebeln_key,
           ty_t_ebeln_key TYPE STANDARD TABLE OF ty_ebeln_key WITH EMPTY KEY,

           BEGIN OF ty_ekpo_key,
             ebeln TYPE ekpo-ebeln,
             ebelp TYPE ekpo-ebelp,
           END OF ty_ekpo_key,
           ty_t_ekpo_key TYPE STANDARD TABLE OF ty_ekpo_key WITH EMPTY KEY,

           BEGIN OF ty_matnr_key,
             matnr TYPE mara-matnr,
           END OF ty_matnr_key,
           ty_t_matnr_key TYPE STANDARD TABLE OF ty_matnr_key WITH EMPTY KEY,

           BEGIN OF ty_tr_key,
             ci_no  TYPE zsd_cil-ci_no,
             ci_lno TYPE zsd_cil-ci_lno,
           END OF ty_tr_key,
           ty_t_tr_key TYPE STANDARD TABLE OF ty_tr_key WITH EMPTY KEY,

           BEGIN OF ty_mblnr_key,
             mblnr TYPE mseg-mblnr,
           END OF ty_mblnr_key,
           ty_t_mblnr_key TYPE STANDARD TABLE OF ty_mblnr_key WITH EMPTY KEY.

    " Data container types (Standard tables sorted for BINARY SEARCH per std 3.13)
    TYPES: BEGIN OF ty_cil,
             ci_no  TYPE zsd_cil-ci_no,
             ci_lno TYPE zsd_cil-ci_lno,
             ebeln  TYPE zsd_cil-ebeln,
             ebelp  TYPE zsd_cil-ebelp,
             matnr  TYPE zsd_cil-matnr,
             meins  TYPE zsd_cil-meins,
             zqty   TYPE zsd_cil-zqty,
             price  TYPE zsd_cil-price,
           END OF ty_cil,
           ty_t_cil TYPE STANDARD TABLE OF ty_cil WITH EMPTY KEY,

           BEGIN OF ty_manifest,
             ci   TYPE zsd_manifest_l-ci,
             mbol TYPE zsd_manifest_l-mbol,
             hbol TYPE zsd_manifest_l-hbol,
           END OF ty_manifest,
           ty_t_manifest TYPE STANDARD TABLE OF ty_manifest WITH EMPTY KEY,

           BEGIN OF ty_ekpo,
             ebeln TYPE ekpo-ebeln,
             ebelp TYPE ekpo-ebelp,
             werks TYPE ekpo-werks,
             menge TYPE ekpo-menge,   " in order unit (EKPO-MEINS)
             umrez TYPE ekpo-umrez,   " order unit -> base unit numerator
             umren TYPE ekpo-umren,   " order unit -> base unit denominator
           END OF ty_ekpo,
           ty_t_ekpo TYPE STANDARD TABLE OF ty_ekpo WITH EMPTY KEY,

           BEGIN OF ty_ekko,
             ebeln TYPE ekko-ebeln,
             lifnr TYPE ekko-lifnr,
             waers TYPE ekko-waers,
           END OF ty_ekko,
           ty_t_ekko TYPE STANDARD TABLE OF ty_ekko WITH EMPTY KEY,

           BEGIN OF ty_mara,
             matnr TYPE mara-matnr,
             mfrpn TYPE mara-mfrpn,
           END OF ty_mara,
           ty_t_mara TYPE STANDARD TABLE OF ty_mara WITH EMPTY KEY,

           BEGIN OF ty_tr_rec,
             ci_no       TYPE zmm_tr_rec-ci_no,
             ci_lno      TYPE zmm_tr_rec-ci_lno,
             mblnr       TYPE zmm_tr_rec-mblnr,
             transportid TYPE zmm_tr_rec-transportid,
             price       TYPE zmm_tr_rec-price,
           END OF ty_tr_rec,
           ty_t_tr_rec TYPE STANDARD TABLE OF ty_tr_rec WITH EMPTY KEY,

           BEGIN OF ty_mseg,
             mblnr TYPE mseg-mblnr,
             mjahr TYPE mseg-mjahr,
             zeile TYPE mseg-zeile,
             matnr TYPE mseg-matnr,
             ebeln TYPE mseg-ebeln,
             ebelp TYPE mseg-ebelp,
             shkzg TYPE mseg-shkzg,
             menge TYPE mseg-menge,   " in base unit
           END OF ty_mseg,
           ty_t_mseg TYPE STANDARD TABLE OF ty_mseg WITH EMPTY KEY.

    DATA: t_cil      TYPE ty_t_cil,
          t_manifest TYPE ty_t_manifest,
          t_ekpo     TYPE ty_t_ekpo,
          t_ekko     TYPE ty_t_ekko,
          t_mara     TYPE ty_t_mara,
          t_tr_rec   TYPE ty_t_tr_rec,
          t_mseg     TYPE ty_t_mseg,
          t_output   TYPE ty_t_output.

    METHODS:
      selection_is_empty
        RETURNING VALUE(re_empty) TYPE abap_bool,
      clear_buffers,
      fetch_driver_data,
      fetch_po_data,
      filter_by_authority,
      fetch_mara_data,
      fetch_tr_and_mseg_data,
      get_received_qty
        IMPORTING
          im_mblnr      TYPE mseg-mblnr
          im_ebeln      TYPE mseg-ebeln
          im_ebelp      TYPE mseg-ebelp
          im_matnr      TYPE mseg-matnr
        RETURNING
          VALUE(re_qty) TYPE mseg-menge,
      build_output,
      display_alv,
      set_column_text
        IMPORTING
          im_columns TYPE REF TO cl_salv_columns_table
          im_col     TYPE lvc_fname
          im_short   TYPE scrtext_s
          im_med     TYPE scrtext_m
          im_long    TYPE scrtext_l.
ENDCLASS.

CLASS lcl_cim_status_report IMPLEMENTATION.

  METHOD get_instance.
    IF rf_instance IS NOT BOUND.
      rf_instance = NEW #( ).
    ENDIF.
    re_instance = rf_instance.
  ENDMETHOD.

  METHOD set_default_layout.
    DATA(st_layout) = cl_salv_layout_service=>get_default_layout(
                        s_key    = VALUE salv_s_layout_key( report = sy-repid )
                        restrict = if_salv_c_layout=>restrict_none ).
    p_vari = st_layout-layout.
  ENDMETHOD.

  METHOD f4_layout.
    DATA(st_layout) = cl_salv_layout_service=>f4_layouts(
                        s_key    = VALUE salv_s_layout_key( report = sy-repid )
                        restrict = if_salv_c_layout=>restrict_none ).
    IF st_layout-layout IS NOT INITIAL.
      p_vari = st_layout-layout.
    ENDIF.
  ENDMETHOD.

  METHOD selection_is_empty.
    " SELECT-OPTIONS are tables WITH HEADER LINE: use [] to test the body.
    " Without [] only the header line is tested, which can be blank while
    " the body holds values (multiple selection, SUBMIT ... WITH ... IN).
    re_empty = xsdbool( so_matnr[] IS INITIAL AND so_hbol[] IS INITIAL ).
  ENDMETHOD.

  METHOD validate_selection.
    " Validate only on Execute / Execute+Print / Background job,
    " not on every Enter or variant load.
    IF sscrfields-ucomm <> 'ONLI' AND
       sscrfields-ucomm <> 'PRIN' AND
       sscrfields-ucomm <> 'SJOB'.
      RETURN.
    ENDIF.

    IF selection_is_empty( ) = abap_true.
      MESSAGE 'Please enter either Material Number or House Bill of Lading.'(e01) TYPE 'E'.
    ENDIF.
  ENDMETHOD.

  METHOD run.
    " Guard for SUBMIT / background runs, where AT SELECTION-SCREEN
    " has no function code and the check above is skipped.
    IF selection_is_empty( ) = abap_true.
      MESSAGE 'Please enter either Material Number or House Bill of Lading.'(e01)
        TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    clear_buffers( ).
    fetch_driver_data( ).

    IF t_cil IS INITIAL.
      MESSAGE 'No records found for the given selection criteria.'(w01) TYPE 'S' DISPLAY LIKE 'W'.
      RETURN.
    ENDIF.

    fetch_po_data( ).
    filter_by_authority( ).

    IF t_cil IS INITIAL.
      MESSAGE 'No authorization to display the selected data.'(w02) TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    fetch_mara_data( ).
    fetch_tr_and_mseg_data( ).
    build_output( ).
    display_alv( ).
  ENDMETHOD.

  METHOD clear_buffers.
    " Singleton lives for the whole internal session: clear state when the
    " user goes back from the ALV to the selection screen and runs again.
    CLEAR: t_cil,
           t_manifest,
           t_ekpo,
           t_ekko,
           t_mara,
           t_tr_rec,
           t_mseg,
           t_output.
  ENDMETHOD.

  METHOD fetch_driver_data.
    DATA: t_ci_keys TYPE ty_t_ci_key.

    IF so_hbol[] IS NOT INITIAL.
      " Drive from ZSD_MANIFEST_L when HBOL is entered (high selectivity)
      SELECT ci, mbol, hbol
        FROM zsd_manifest_l
        WHERE hbol IN @so_hbol
        INTO TABLE @t_manifest.

      IF t_manifest IS INITIAL.
        RETURN.
      ENDIF.

      SORT t_manifest BY ci.

      t_ci_keys = VALUE #( FOR w_manifest IN t_manifest
                           WHERE ( ci IS NOT INITIAL )
                           ( ci = w_manifest-ci ) ).
      SORT t_ci_keys BY ci.
      DELETE ADJACENT DUPLICATES FROM t_ci_keys COMPARING ci.

      IF t_ci_keys IS NOT INITIAL.
        SELECT ci_no, ci_lno, ebeln, ebelp, matnr, meins, zqty, price
          FROM zsd_cil
          FOR ALL ENTRIES IN @t_ci_keys
          WHERE ci_no = @t_ci_keys-ci
            AND matnr IN @so_matnr
          INTO TABLE @t_cil.
      ENDIF.

    ELSE.
      " Drive from ZSD_CIL when only Material Number is entered
      " (needs a secondary index on ZSD_CIL-MATNR)
      SELECT ci_no, ci_lno, ebeln, ebelp, matnr, meins, zqty, price
        FROM zsd_cil
        WHERE matnr IN @so_matnr
        INTO TABLE @t_cil.

      IF t_cil IS INITIAL.
        RETURN.
      ENDIF.

      t_ci_keys = VALUE #( FOR w_cil IN t_cil
                           WHERE ( ci_no IS NOT INITIAL )
                           ( ci = w_cil-ci_no ) ).
      SORT t_ci_keys BY ci.
      DELETE ADJACENT DUPLICATES FROM t_ci_keys COMPARING ci.

      IF t_ci_keys IS NOT INITIAL.
        SELECT ci, mbol, hbol
          FROM zsd_manifest_l
          FOR ALL ENTRIES IN @t_ci_keys
          WHERE ci = @t_ci_keys-ci
          INTO TABLE @t_manifest.

        SORT t_manifest BY ci.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD fetch_po_data.
    " 1. Fetch EKPO using deduplicated EBELN + EBELP (Primary Key)
    DATA(t_ekpo_keys) = VALUE ty_t_ekpo_key( FOR w_cil IN t_cil
                                             WHERE ( ebeln IS NOT INITIAL )
                                             ( ebeln = w_cil-ebeln
                                               ebelp = w_cil-ebelp ) ).
    SORT t_ekpo_keys BY ebeln ebelp.
    DELETE ADJACENT DUPLICATES FROM t_ekpo_keys COMPARING ebeln ebelp.

    IF t_ekpo_keys IS NOT INITIAL.
      SELECT ebeln, ebelp, werks, menge, umrez, umren
        FROM ekpo
        FOR ALL ENTRIES IN @t_ekpo_keys
        WHERE ebeln = @t_ekpo_keys-ebeln
          AND ebelp = @t_ekpo_keys-ebelp
        INTO TABLE @t_ekpo.

      SORT t_ekpo BY ebeln ebelp.
    ENDIF.

    " 2. Fetch EKKO separately using deduplicated EBELN only (Primary Key)
    DATA(t_ekko_keys) = VALUE ty_t_ebeln_key( FOR w_ekpo_key IN t_ekpo_keys
                                              ( ebeln = w_ekpo_key-ebeln ) ).
    DELETE ADJACENT DUPLICATES FROM t_ekko_keys COMPARING ebeln.

    IF t_ekko_keys IS NOT INITIAL.
      SELECT ebeln, lifnr, waers
        FROM ekko
        FOR ALL ENTRIES IN @t_ekko_keys
        WHERE ebeln = @t_ekko_keys-ebeln
        INTO TABLE @t_ekko.

      SORT t_ekko BY ebeln.
    ENDIF.
  ENDMETHOD.

  METHOD filter_by_authority.
    " Plant-level display check on the PO plant.
    " Align the authorization object with your security concept.
    DATA: t_plant_ok  TYPE SORTED TABLE OF ekpo-werks WITH UNIQUE KEY table_line,
          t_plant_bad TYPE SORTED TABLE OF ekpo-werks WITH UNIQUE KEY table_line.

    LOOP AT t_ekpo ASSIGNING FIELD-SYMBOL(<fs_ekpo>).
      IF line_exists( t_plant_ok[ table_line = <fs_ekpo>-werks ] ) OR
         line_exists( t_plant_bad[ table_line = <fs_ekpo>-werks ] ).
        CONTINUE.
      ENDIF.

      AUTHORITY-CHECK OBJECT 'M_BEST_WRK'
        ID 'ACTVT' FIELD '03'
        ID 'WERKS' FIELD <fs_ekpo>-werks.
      IF sy-subrc = 0.
        INSERT <fs_ekpo>-werks INTO TABLE t_plant_ok.
      ELSE.
        INSERT <fs_ekpo>-werks INTO TABLE t_plant_bad.
      ENDIF.
    ENDLOOP.

    IF t_plant_bad IS INITIAL.
      RETURN.
    ENDIF.

    LOOP AT t_cil ASSIGNING FIELD-SYMBOL(<fs_cil>).
      READ TABLE t_ekpo ASSIGNING <fs_ekpo>
        WITH KEY ebeln = <fs_cil>-ebeln
                 ebelp = <fs_cil>-ebelp
        BINARY SEARCH.
      IF sy-subrc = 0 AND line_exists( t_plant_bad[ table_line = <fs_ekpo>-werks ] ).
        DELETE t_cil.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD fetch_mara_data.
    DATA(t_mat_keys) = VALUE ty_t_matnr_key( FOR w_cil IN t_cil
                                             WHERE ( matnr IS NOT INITIAL )
                                             ( matnr = w_cil-matnr ) ).
    SORT t_mat_keys BY matnr.
    DELETE ADJACENT DUPLICATES FROM t_mat_keys COMPARING matnr.

    IF t_mat_keys IS NOT INITIAL.
      SELECT matnr, mfrpn
        FROM mara
        FOR ALL ENTRIES IN @t_mat_keys
        WHERE matnr = @t_mat_keys-matnr
        INTO TABLE @t_mara.

      SORT t_mara BY matnr.
    ENDIF.
  ENDMETHOD.

  METHOD fetch_tr_and_mseg_data.
    " 1. Fetch ZMM_TR_REC using CI_NO & CI_LNO
    "    A CI line can have several records (partial receipts / transports).
    DATA(t_tr_keys) = VALUE ty_t_tr_key( FOR w_cil IN t_cil
                                         WHERE ( ci_no IS NOT INITIAL )
                                         ( ci_no  = w_cil-ci_no
                                           ci_lno = w_cil-ci_lno ) ).
    SORT t_tr_keys BY ci_no ci_lno.
    DELETE ADJACENT DUPLICATES FROM t_tr_keys COMPARING ci_no ci_lno.

    IF t_tr_keys IS INITIAL.
      RETURN.
    ENDIF.

    " NOTE: add the remaining key fields of ZMM_TR_REC to this field list,
    " otherwise FOR ALL ENTRIES drops rows that are identical in these fields.
    SELECT ci_no, ci_lno, mblnr, transportid, price
      FROM zmm_tr_rec
      FOR ALL ENTRIES IN @t_tr_keys
      WHERE ci_no  = @t_tr_keys-ci_no
        AND ci_lno = @t_tr_keys-ci_lno
      INTO TABLE @t_tr_rec.

    IF t_tr_rec IS INITIAL.
      RETURN.
    ENDIF.

    SORT t_tr_rec BY ci_no ci_lno mblnr.

    " 2. Fetch MSEG using MBLNR (MANDT+MBLNR is the leading part of MSEG~0).
    "    MJAHR is not stored in ZMM_TR_REC, so the same MBLNR can exist in
    "    more than one year. EBELN/EBELP/MATNR are selected and matched in
    "    GET_RECEIVED_QTY so only the GR lines of this PO item are counted.
    "    Full primary key (MBLNR, MJAHR, ZEILE) prevents implicit DISTINCT row loss.
    DATA(t_mblnr_keys) = VALUE ty_t_mblnr_key( FOR w_tr_rec IN t_tr_rec
                                               WHERE ( mblnr IS NOT INITIAL )
                                               ( mblnr = w_tr_rec-mblnr ) ).
    SORT t_mblnr_keys BY mblnr.
    DELETE ADJACENT DUPLICATES FROM t_mblnr_keys COMPARING mblnr.

    IF t_mblnr_keys IS NOT INITIAL.
      SELECT mblnr, mjahr, zeile, matnr, ebeln, ebelp, shkzg, menge
        FROM mseg
        FOR ALL ENTRIES IN @t_mblnr_keys
        WHERE mblnr = @t_mblnr_keys-mblnr
          AND matnr IN @so_matnr
        INTO TABLE @t_mseg.

      SORT t_mseg BY mblnr ebeln ebelp matnr.
    ENDIF.
  ENDMETHOD.

  METHOD get_received_qty.
    " Net received quantity (base unit) of one material document for one
    " PO item. SHKZG = 'H' (credit, e.g. 102 reversal line) is subtracted.
    READ TABLE t_mseg TRANSPORTING NO FIELDS
      WITH KEY mblnr = im_mblnr
               ebeln = im_ebeln
               ebelp = im_ebelp
               matnr = im_matnr
      BINARY SEARCH.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    DATA(lv_tabix) = sy-tabix.
    LOOP AT t_mseg ASSIGNING FIELD-SYMBOL(<fs_mseg>) FROM lv_tabix.
      IF <fs_mseg>-mblnr <> im_mblnr OR
         <fs_mseg>-ebeln <> im_ebeln OR
         <fs_mseg>-ebelp <> im_ebelp OR
         <fs_mseg>-matnr <> im_matnr.
        EXIT.
      ENDIF.

      IF <fs_mseg>-shkzg = 'H'.
        re_qty = re_qty - <fs_mseg>-menge.
      ELSE.
        re_qty = re_qty + <fs_mseg>-menge.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD build_output.
    DATA: w_output     TYPE ty_output,
          lv_mb_qty    TYPE mseg-menge,
          lv_tabix     TYPE sy-tabix,
          t_mblnr_done TYPE SORTED TABLE OF mseg-mblnr WITH UNIQUE KEY table_line.

    LOOP AT t_cil ASSIGNING FIELD-SYMBOL(<fs_cil>).
      CLEAR: w_output, t_mblnr_done.

      w_output-ebeln   = <fs_cil>-ebeln.
      w_output-ebelp   = <fs_cil>-ebelp.
      w_output-matnr   = <fs_cil>-matnr.
      w_output-ci_no   = <fs_cil>-ci_no.
      w_output-meins   = <fs_cil>-meins.
      w_output-inv_val = <fs_cil>-zqty * <fs_cil>-price.

      " Binary Search Lookup: MARA
      READ TABLE t_mara ASSIGNING FIELD-SYMBOL(<fs_mara>)
        WITH KEY matnr = <fs_cil>-matnr
        BINARY SEARCH.
      IF sy-subrc = 0.
        w_output-mfrpn = <fs_mara>-mfrpn.
      ENDIF.

      " Binary Search Lookup: EKPO
      " EKPO-MENGE is in order unit; convert to base unit so it can be
      " compared with MSEG-MENGE (base unit).
      READ TABLE t_ekpo ASSIGNING FIELD-SYMBOL(<fs_ekpo>)
        WITH KEY ebeln = <fs_cil>-ebeln
                 ebelp = <fs_cil>-ebelp
        BINARY SEARCH.
      IF sy-subrc = 0.
        IF <fs_ekpo>-umren <> 0.
          w_output-po_qty = <fs_ekpo>-menge * <fs_ekpo>-umrez / <fs_ekpo>-umren.
        ELSE.
          w_output-po_qty = <fs_ekpo>-menge.
        ENDIF.
      ENDIF.

      " Binary Search Lookup: EKKO
      READ TABLE t_ekko ASSIGNING FIELD-SYMBOL(<fs_ekko>)
        WITH KEY ebeln = <fs_cil>-ebeln
        BINARY SEARCH.
      IF sy-subrc = 0.
        w_output-lifnr = <fs_ekko>-lifnr.
        w_output-waers = <fs_ekko>-waers.   " replace if ZSD_CIL holds its own currency
      ENDIF.

      " Binary Search Lookup: Manifest
      READ TABLE t_manifest ASSIGNING FIELD-SYMBOL(<fs_manifest>)
        WITH KEY ci = <fs_cil>-ci_no
        BINARY SEARCH.
      IF sy-subrc = 0.
        w_output-mbol = <fs_manifest>-mbol.
        w_output-hbol = <fs_manifest>-hbol.
      ENDIF.

      " All Transport Records of this CI line (partial receipts) & MSEG
      READ TABLE t_tr_rec TRANSPORTING NO FIELDS
        WITH KEY ci_no  = <fs_cil>-ci_no
                 ci_lno = <fs_cil>-ci_lno
        BINARY SEARCH.
      IF sy-subrc = 0.
        lv_tabix = sy-tabix.
        LOOP AT t_tr_rec ASSIGNING FIELD-SYMBOL(<fs_tr_rec>) FROM lv_tabix.
          IF <fs_tr_rec>-ci_no  <> <fs_cil>-ci_no OR
             <fs_tr_rec>-ci_lno <> <fs_cil>-ci_lno.
            EXIT.
          ENDIF.

          IF w_output-transportid IS INITIAL.
            w_output-transportid = <fs_tr_rec>-transportid.
          ENDIF.

          IF <fs_tr_rec>-mblnr IS INITIAL.
            CONTINUE.
          ENDIF.

          " Count each material document only once per CI line
          INSERT <fs_tr_rec>-mblnr INTO TABLE t_mblnr_done.
          IF sy-subrc <> 0.
            CONTINUE.
          ENDIF.

          lv_mb_qty = get_received_qty( im_mblnr = <fs_tr_rec>-mblnr
                                        im_ebeln = <fs_cil>-ebeln
                                        im_ebelp = <fs_cil>-ebelp
                                        im_matnr = <fs_cil>-matnr ).

          w_output-rec_qty         = w_output-rec_qty + lv_mb_qty.
          w_output-tot_inv_val_rec = w_output-tot_inv_val_rec + <fs_tr_rec>-price * lv_mb_qty.
        ENDLOOP.
      ENDIF.

      " NOTE: if one PO item is split over several CI lines, this is
      " pending against the full PO quantity per CI line - confirm the rule.
      w_output-pend_rec_qty = w_output-po_qty - w_output-rec_qty.

      APPEND w_output TO t_output.
    ENDLOOP.
  ENDMETHOD.

  METHOD display_alv.
    DATA: rf_alv       TYPE REF TO cl_salv_table,
          rf_functions TYPE REF TO cl_salv_functions_list,
          rf_columns   TYPE REF TO cl_salv_columns_table,
          rf_display   TYPE REF TO cl_salv_display_settings,
          rf_layout    TYPE REF TO cl_salv_layout,
          st_key       TYPE salv_s_layout_key.

    TRY.
        cl_salv_table=>factory(
          IMPORTING
            r_salv_table = rf_alv
          CHANGING
            t_table      = t_output ).

        " Enable standard ALV functions (Export, Filter, Sort, Totals)
        rf_functions = rf_alv->get_functions( ).
        rf_functions->set_all( abap_true ).

        " Enable saving user/global ALV layout variants + initial layout
        rf_layout = rf_alv->get_layout( ).
        st_key-report = sy-repid.
        rf_layout->set_key( st_key ).
        rf_layout->set_save_restriction( if_salv_c_layout=>restrict_none ).
        rf_layout->set_default( abap_true ).
        IF p_vari IS NOT INITIAL.
          rf_layout->set_initial_layout( p_vari ).
        ENDIF.

        " Display settings
        rf_display = rf_alv->get_display_settings( ).
        rf_display->set_striped_pattern( abap_true ).
        rf_display->set_list_header( CONV #( 'Commercial Invoice Manifest Status Report'(t01) ) ).

        " Optimize widths & set headers for calculated columns
        rf_columns = rf_alv->get_columns( ).
        rf_columns->set_optimize( abap_true ).

        set_column_text( im_columns = rf_columns im_col = 'PO_QTY'
                         im_short = 'PO Qty' im_med = 'PO Quantity' im_long = 'Purchase Order QTY' ).
        set_column_text( im_columns = rf_columns im_col = 'REC_QTY'
                         im_short = 'Rec. Qty' im_med = 'Received QTY' im_long = 'Received QTY' ).
        set_column_text( im_columns = rf_columns im_col = 'PEND_REC_QTY'
                         im_short = 'Pend. Qty' im_med = 'Pending Rec QTY' im_long = 'Pending Received QTY' ).
        set_column_text( im_columns = rf_columns im_col = 'INV_VAL'
                         im_short = 'Inv. Val' im_med = 'Invoice Value' im_long = 'Invoice Value' ).
        set_column_text( im_columns = rf_columns im_col = 'TOT_INV_VAL_REC'
                         im_short = 'Tot InvRec' im_med = 'Tot Inv Val Rec' im_long = 'Total Invoice Value Received' ).

        " Unit / currency reference columns (correct decimals per unit & currency)
        rf_columns->get_column( 'PO_QTY' )->set_quantity_column( 'MEINS' ).
        rf_columns->get_column( 'REC_QTY' )->set_quantity_column( 'MEINS' ).
        rf_columns->get_column( 'PEND_REC_QTY' )->set_quantity_column( 'MEINS' ).
        rf_columns->get_column( 'INV_VAL' )->set_currency_column( 'WAERS' ).
        rf_columns->get_column( 'TOT_INV_VAL_REC' )->set_currency_column( 'WAERS' ).

        rf_alv->display( ).

      CATCH cx_salv_error INTO DATA(rf_err).
        " Type E in START-OF-SELECTION ends the program; S + DISPLAY LIKE E
        " shows the error and returns to the selection screen.
        MESSAGE rf_err->get_text( ) TYPE 'S' DISPLAY LIKE 'E'.
    ENDTRY.
  ENDMETHOD.

  METHOD set_column_text.
    TRY.
        DATA(rf_col) = im_columns->get_column( im_col ).
        rf_col->set_short_text( im_short ).
        rf_col->set_medium_text( im_med ).
        rf_col->set_long_text( im_long ).
      CATCH cx_salv_not_found.
        " Ignore if column not found
    ENDTRY.
  ENDMETHOD.

ENDCLASS.
