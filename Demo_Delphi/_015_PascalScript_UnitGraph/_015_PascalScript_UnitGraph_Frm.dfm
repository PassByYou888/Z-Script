object _015_PascalScript_UnitGraph_Form: T_015_PascalScript_UnitGraph_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 015 - Unit Graph'
  ClientHeight = 760
  ClientWidth = 1200
  Color = clBtnFace
  Constraints.MinHeight = 600
  Constraints.MinWidth = 960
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
  object Tool_Panel: TPanel
    Left = 0
    Top = 0
    Width = 1200
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object Load_Button: TButton
      Left = 8
      Top = 12
      Width = 150
      Height = 32
      Caption = 'Load project (F7)'
      TabOrder = 0
      OnClick = Load_ButtonClick
    end
    object Export_Button: TButton
      Left = 168
      Top = 12
      Width = 180
      Height = 32
      Caption = 'Export graph (F9)'
      TabOrder = 1
      OnClick = Export_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 364
      Top = 20
      Width = 810
      Height = 21
      Caption = 'Edges come from the symbol database: uses / used-by of every parsed unit'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 739
    Width = 1200
    Height = 21
    Panels = <
      item
        Width = 430
      end
      item
        Width = 380
      end
      item
        Width = 150
      end>
    SimplePanel = False
  end
  object Left_Panel: TPanel
    Left = 0
    Top = 56
    Width = 320
    Height = 683
    Align = alLeft
    BevelOuter = bvNone
    TabOrder = 2
    object Units_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 320
      Height = 683
      Align = alClient
      Caption = ' units in the parse tree '
      TabOrder = 0
      object Units_List: TListBox
        Left = 2
        Top = 23
        Width = 316
        Height = 658
        Align = alClient
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -16
        Font.Name = 'Consolas'
        Font.Style = []
        ItemHeight = 21
        ParentFont = False
        TabOrder = 0
        OnClick = Units_ListClick
      end
    end
  end
  object Split_Left: TSplitter
    Left = 320
    Top = 56
    Width = 6
    Height = 683
    Align = alLeft
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Work_Panel: TPanel
    Left = 326
    Top = 56
    Width = 874
    Height = 683
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 4
    object Details_Group: TGroupBox
      Left = 0
      Top = 471
      Width = 874
      Height = 212
      Align = alBottom
      Caption = ' selected unit '
      TabOrder = 0
      object Details_Memo: TMemo
        Left = 2
        Top = 23
        Width = 870
        Height = 187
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
    object Split_Out: TSplitter
      Left = 0
      Top = 465
      Width = 874
      Height = 6
      Align = alBottom
      Beveled = True
      Color = clBtnShadow
      ParentColor = False
    end
    object Graph_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 874
      Height = 465
      Align = alClient
      Caption = ' dependency graph '
      TabOrder = 2
      object Graph_Memo: TMemo
        Left = 2
        Top = 23
        Width = 870
        Height = 440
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
  object Ui_Timer: TTimer
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 24
    Top = 640
  end
end
