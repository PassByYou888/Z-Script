object _007_PascalScript_Library_Form: T_007_PascalScript_Library_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 007 - Script Library'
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
      Width = 180
      Height = 36
      Caption = 'Run All (F9)'
      TabOrder = 0
      OnClick = Run_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 460
      Top = 18
      Width = 708
      Height = 21
      Alignment = taRightJustify
      Caption = 'cases loaded from the json file next to the exe'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 701
    Width = 1180
    Height = 19
    Panels = <
      item
        Width = 360
      end
      item
        Width = 300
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
    object Case_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 380
      Height = 645
      Align = alLeft
      Caption = ' cases '
      TabOrder = 0
      object Cases_View: TListView
        Left = 4
        Top = 25
        Width = 372
        Height = 616
        Align = alClient
        Columns = <
          item
            Caption = 'case'
            Width = 190
          end
          item
            Caption = 'result'
            Width = 120
          end>
        RowSelect = True
        TabOrder = 0
        ViewStyle = vsReport
        OnSelectItem = Cases_ViewSelectItem
      end
    end
    object Split_1: TSplitter
      Left = 380
      Top = 0
      Width = 6
      Height = 645
      Align = alLeft
    end
    object Right_Panel: TPanel
      Left = 386
      Top = 0
      Width = 794
      Height = 645
      Align = alClient
      BevelOuter = bvNone
      TabOrder = 1
      object Source_Group: TGroupBox
        Left = 0
        Top = 0
        Width = 794
        Height = 340
        Align = alTop
        Caption = ' source '
        TabOrder = 0
        object Source_Memo: TMemo
          Left = 4
          Top = 25
          Width = 786
          Height = 311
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
        Top = 340
        Width = 794
        Height = 6
        Align = alTop
      end
      object Output_Group: TGroupBox
        Left = 0
        Top = 346
        Width = 794
        Height = 299
        Align = alClient
        Caption = ' output vs expected '
        TabOrder = 1
        object Output_Memo: TMemo
          Left = 4
          Top = 25
          Width = 786
          Height = 270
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
