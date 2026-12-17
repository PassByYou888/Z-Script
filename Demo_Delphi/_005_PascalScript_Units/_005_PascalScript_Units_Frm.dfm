object _005_PascalScript_Units_Form: T_005_PascalScript_Units_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 005 - Unit System'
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
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnKeyDown = FormKeyDown
  OnShow = FormShow
  PixelsPerInch = 96
  TextHeight = 21
  object Tool_Panel: TPanel
    Left = 0
    Top = 0
    Width = 1180
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object Run_Button: TButton
      Left = 12
      Top = 10
      Width = 150
      Height = 36
      Caption = 'Run (F9)'
      TabOrder = 0
      OnClick = Run_ButtonClick
    end
    object Reload_Button: TButton
      Left = 174
      Top = 10
      Width = 170
      Height = 36
      Caption = 'Reload Units'
      TabOrder = 1
      OnClick = Reload_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 620
      Top = 18
      Width = 548
      Height = 21
      Alignment = taRightJustify
      Caption = 'units resolved from the exe folder via UnitAliases'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 701
    Width = 1180
    Height = 19
    Panels = <
      item
        Width = 460
      end
      item
        Width = 240
      end
      item
        Width = 150
      end>
  end
  object Left_Panel: TPanel
    Left = 0
    Top = 56
    Width = 300
    Height = 645
    Align = alLeft
    BevelOuter = bvNone
    TabOrder = 1
    object Units_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 300
      Height = 645
      Align = alClient
      Caption = ' units in this project '
      TabOrder = 0
      object Units_List: TListBox
        Left = 4
        Top = 25
        Width = 292
        Height = 616
        Align = alClient
        ItemHeight = 21
        TabOrder = 0
        OnClick = Units_ListClick
      end
    end
  end
  object Split_Left: TSplitter
    Left = 300
    Top = 56
    Width = 6
    Height = 645
    Align = alLeft
  end
  object Right_Panel: TPanel
    Left = 306
    Top = 56
    Width = 874
    Height = 645
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 2
    object Source_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 874
      Height = 380
      Align = alTop
      Caption = ' source '
      TabOrder = 0
      object Source_Memo: TMemo
        Left = 4
        Top = 25
        Width = 866
        Height = 351
        Align = alClient
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -16
        Font.Name = 'Consolas'
        Font.Style = []
        ParentFont = False
        ScrollBars = ssBoth
        TabOrder = 0
        WordWrap = False
      end
    end
    object Split_H: TSplitter
      Left = 0
      Top = 380
      Width = 874
      Height = 6
      Align = alTop
    end
    object Output_Group: TGroupBox
      Left = 0
      Top = 386
      Width = 874
      Height = 259
      Align = alClient
      Caption = ' output '
      TabOrder = 1
      object Output_Memo: TMemo
        Left = 4
        Top = 25
        Width = 866
        Height = 230
        Align = alClient
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -16
        Font.Name = 'Consolas'
        Font.Style = []
        ParentFont = False
        ScrollBars = ssBoth
        TabOrder = 0
        WordWrap = False
      end
    end
  end
  object Ui_Timer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = Ui_TimerTimer
    Left = 720
    Top = 8
  end
end
