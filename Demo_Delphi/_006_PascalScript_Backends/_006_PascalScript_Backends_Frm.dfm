object _006_PascalScript_Backends_Form: T_006_PascalScript_Backends_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 006 - Execution Backends'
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
      Width = 190
      Height = 36
      Caption = 'Run Both (F9)'
      TabOrder = 0
      OnClick = Run_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 420
      Top = 18
      Width = 748
      Height = 21
      Alignment = taRightJustify
      Caption = 'same script, two execution backends, identical checksum'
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
        Width = 320
      end
      item
        Width = 150
      end>
  end
  object Main_Panel: TPanel
    Left = 0
    Top = 56
    Width = 1180
    Height = 645
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 1
    object Source_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 560
      Height = 645
      Align = alLeft
      Caption = ' benchmark script '
      TabOrder = 0
      object Source_Memo: TMemo
        Left = 4
        Top = 25
        Width = 552
        Height = 616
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
    object Split_1: TSplitter
      Left = 560
      Top = 0
      Width = 6
      Height = 645
      Align = alLeft
    end
    object Right_Panel: TPanel
      Left = 566
      Top = 0
      Width = 614
      Height = 645
      Align = alClient
      BevelOuter = bvNone
      TabOrder = 2
      object Result_Group: TGroupBox
        Left = 0
        Top = 0
        Width = 614
        Height = 300
        Align = alTop
        Caption = ' measurements '
        TabOrder = 0
        object Results_View: TListView
          Left = 4
          Top = 25
          Width = 606
          Height = 271
          Align = alClient
          Columns = <
            item
              Caption = 'backend'
              Width = 190
            end
            item
              Caption = 'time (ms)'
              Width = 140
            end
            item
              Caption = 'checksum'
              Width = 160
            end>
          RowSelect = True
          TabOrder = 0
          ViewStyle = vsReport
        end
      end
      object Split_H: TSplitter
        Left = 0
        Top = 300
        Width = 614
        Height = 6
        Align = alTop
      end
      object Output_Group: TGroupBox
        Left = 0
        Top = 306
        Width = 614
        Height = 339
        Align = alClient
        Caption = ' output '
        TabOrder = 1
        object Output_Memo: TMemo
          Left = 4
          Top = 25
          Width = 606
          Height = 310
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
  end
  object Ui_Timer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = Ui_TimerTimer
    Left = 720
    Top = 8
  end
end
