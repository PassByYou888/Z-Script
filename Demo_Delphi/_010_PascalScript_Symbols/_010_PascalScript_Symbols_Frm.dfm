object _010_PascalScript_Symbols_Form: T_010_PascalScript_Symbols_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 010 - Symbol Browser'
  ClientHeight = 720
  ClientWidth = 1180
  Color = clBtnFace
  Constraints.MinHeight = 560
  Constraints.MinWidth = 1000
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -16
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  OldCreateOrder = False
  Position = poScreenCenter
  OnClose = FormClose
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnKeyDown = FormKeyDown
  OnShow = FormShow
  PixelsPerInch = 96
  TextHeight = 21
  object Left_Panel: TPanel
    Left = 0
    Top = 56
    Width = 340
    Height = 643
    Align = alLeft
    BevelOuter = bvNone
    TabOrder = 0
    object Units_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 340
      Height = 190
      Align = alTop
      Caption = ' units in this program '
      TabOrder = 0
      object Units_List: TListBox
        Left = 2
        Top = 23
        Width = 336
        Height = 165
        Align = alClient
        ItemHeight = 21
        TabOrder = 0
        OnClick = Units_ListClick
      end
    end
    object Symbols_Group: TGroupBox
      Left = 0
      Top = 190
      Width = 340
      Height = 453
      Align = alClient
      Caption = ' declarations '
      TabOrder = 1
      object Symbols_Tree: TTreeView
        Left = 2
        Top = 23
        Width = 336
        Height = 428
        Align = alClient
        Indent = 19
        ReadOnly = True
        RowSelect = True
        TabOrder = 0
        OnChange = Symbols_TreeChange
      end
    end
  end
  object Split_Left: TSplitter
    Left = 340
    Top = 56
    Width = 6
    Height = 643
    Align = alLeft
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Right_Panel: TPanel
    Left = 346
    Top = 56
    Width = 834
    Height = 643
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 2
    object Details_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 834
      Height = 330
      Align = alTop
      Caption = ' selected declaration '
      TabOrder = 0
      object Symbol_Memo: TMemo
        Left = 2
        Top = 23
        Width = 830
        Height = 305
        Align = alClient
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -16
        Font.Name = 'Consolas'
        Font.Style = []
        ParentFont = False
        ReadOnly = True
        ScrollBars = ssBoth
        TabOrder = 0
        WordWrap = False
      end
    end
    object Split_H: TSplitter
      Left = 0
      Top = 330
      Width = 834
      Height = 6
      Align = alTop
      Beveled = True
      Color = clBtnShadow
      ParentColor = False
    end
    object Summary_Group: TGroupBox
      Left = 0
      Top = 336
      Width = 834
      Height = 307
      Align = alClient
      Caption = ' database summary '
      TabOrder = 2
      object Summary_Memo: TMemo
        Left = 2
        Top = 23
        Width = 830
        Height = 282
        Align = alClient
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -16
        Font.Name = 'Consolas'
        Font.Style = []
        ParentFont = False
        ReadOnly = True
        ScrollBars = ssBoth
        TabOrder = 0
        WordWrap = False
      end
    end
  end
  object Tool_Panel: TPanel
    Left = 0
    Top = 0
    Width = 1180
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 3
    object Rebuild_Button: TButton
      Left = 8
      Top = 12
      Width = 130
      Height = 32
      Caption = 'Rebuild (F9)'
      TabOrder = 0
      OnClick = Rebuild_ButtonClick
    end
    object Filter_Button: TButton
      Left = 148
      Top = 12
      Width = 110
      Height = 32
      Caption = 'Filter'
      TabOrder = 1
      OnClick = Filter_ButtonClick
    end
    object Filter_Edit: TEdit
      Left = 266
      Top = 14
      Width = 260
      Height = 29
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -16
      Font.Name = 'Consolas'
      Font.Style = []
      ParentFont = False
      TabOrder = 2
      Text = 'Add'
    end
    object Hint_Label: TLabel
      Left = 542
      Top = 20
      Width = 620
      Height = 21
      Caption = 'Filter matches name or full name over every unit; empty filter shows the root tree'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 699
    Width = 1180
    Height = 21
    Panels = <
      item
        Width = 460
      end
      item
        Width = 300
      end
      item
        Width = 120
      end>
    SimplePanel = False
  end
  object Ui_Timer: TTimer
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 24
    Top = 640
  end
end
