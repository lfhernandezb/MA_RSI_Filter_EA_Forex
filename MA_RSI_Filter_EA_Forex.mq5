//+------------------------------------------------------------------+
//|                                     MA_RSI_Filter_EA_Forex.mq5 |
//|                             Copyright 2023, The MQL5 Community |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, The MQL5 Community"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include <Trade/Trade.mqh>

// --- Inputs de Trading ---
input double         Lot_Size         = 0.01;      // Volumen de Lote
input int            Stop_Loss_Pips   = 150;       // Stop Loss en Puntos (ej: 50 pips * 10 = 500 puntos)
input int            Take_Profit_Pips = 150;      // Take Profit en Puntos (ej: 100 pips * 10 = 1000 puntos)
input ulong         Magic_Number     = 12345; // "MA_RSI_123"; // Número Mágico para identificar órdenes

// --- Inputs de Medias Móviles (MA) ---
input int            Fast_MA_Period   = 21;        // Periodo de la MA Rápida
input int            Slow_MA_Period   = 50;        // Periodo de la MA Lenta
input ENUM_MA_METHOD MA_Method        = MODE_EMA;  // Método de la MA (EMA, SMA, etc.)
input ENUM_APPLIED_PRICE MA_Applied   = PRICE_CLOSE; // Precio Aplicado

// --- Inputs del RSI ---
input int            RSI_Period       = 14;        // Periodo del RSI
input int            RSI_Oversold     = 35;        // Nivel de Sobrevendido (Ajustado para confirmación)
input int            RSI_Overbought   = 65;        // Nivel de Sobrecomprado (Ajustado para confirmación)

// --- FILTRO CLAVE: Inputs de Consolidación del RSI ---
// Si el RSI se mantiene entre estos valores, el mercado es lateral y NO se opera.
input int            RSI_Consolidation_Lower = 45; // Límite Inferior de Consolidación
input int            RSI_Consolidation_Upper = 55; // Límite Superior de Consolidación

// --- Handles de los Indicadores ---
int h_fast_ma;
int h_slow_ma;
int h_rsi;

// Global variable (declare outside OnTick, at the top of your file)
datetime lastBarTime = 0;

//+------------------------------------------------------------------+
//| Función de Inicialización del EA                                 |
//+------------------------------------------------------------------+
int OnInit()
{
   // 1. Crear Handles para las Medias Móviles
   h_fast_ma = iMA(_Symbol, _Period, Fast_MA_Period, 0, MA_Method, MA_Applied);
   h_slow_ma = iMA(_Symbol, _Period, Slow_MA_Period, 0, MA_Method, MA_Applied);

   // 2. Crear Handle para el RSI
   h_rsi = iRSI(_Symbol, _Period, RSI_Period, MA_Applied);

   // 3. Verificar si los Handles se crearon correctamente
   if(h_fast_ma == INVALID_HANDLE || h_slow_ma == INVALID_HANDLE || h_rsi == INVALID_HANDLE)
   {
      Print("Error al crear handles de indicadores. Error: ", GetLastError());
      return(INIT_FAILED);
   } 
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Función Principal (cada Tick o nueva barra)                      |
//+------------------------------------------------------------------+
void OnTick()
{
   // Only execute when a new M1 candle opens
   datetime currentBarTime = iTime(_Symbol, PERIOD_M1, 0);
   if(currentBarTime == lastBarTime)
      return; // Same candle, do nothing
   
   lastBarTime = currentBarTime;
   
   // Print("Init OnTick");
      
   // Si hay una posición abierta, no hacemos nada para evitar sobre-operar
   if(PositionSelect(_Symbol)) return;

   // 1. Array para almacenar los datos de los indicadores
   double fast_ma_array[3], slow_ma_array[3], rsi_array[3];
   
   // 2. Copiar buffers
   if(CopyBuffer(h_fast_ma, 0, 0, 3, fast_ma_array) <= 0 ||
      CopyBuffer(h_slow_ma, 0, 0, 3, slow_ma_array) <= 0 ||
      CopyBuffer(h_rsi,     0, 0, 3, rsi_array)     <= 0)
   {
       Print("Error al copiar datos de indicadores.");
       return;
   }
      
   // Current and previous values
   double fast_ma_curr = fast_ma_array[2];
   double fast_ma_prev = fast_ma_array[1];
   
   double slow_ma_curr = slow_ma_array[2];
   double slow_ma_prev = slow_ma_array[1];
   
   double rsi_curr = GetRSI(14, 1); // last closed bar // rsi_array[2];
   double rsi_prev = GetRSI(14, 2); // 2 bars ago // rsi_array[1];
   
   /*
   // --- SMA del RSI ---
   
   int smaPeriod = 14;
   
   double sum = 0;
   int count = 0;

   for(int i = 0; i < ArraySize(rsi_array); i++)
   {
      sum += rsi_array[i];
      count++;
   }
     
   double smaRsi_curr = sum / count;   
   */
   // --- FILTRO CLAVE DE CONSOLIDACIÓN ---
   // Si el RSI se encuentra en la zona central y "perezosa", el mercado está lateral.
   /*
   if (rsi_curr >= RSI_Consolidation_Lower && rsi_curr <= RSI_Consolidation_Upper)
   {
       // Print("Filtro de Consolidación Activo: RSI en zona central. No se opera.");
       return; // Salir de la función. No se genera ninguna señal.
   }
   */
   // --- Reglas de Trading (Basadas en Cruce de MA y Confirmación de Momento del RSI) ---
   // --- 1. DETECCIÓN DE SEÑALES DE CRUCE ---
   
   // --- SEÑAL DE COMPRA (LONG) ---
   bool buy_cross  = (fast_ma_prev <= slow_ma_prev && fast_ma_curr > slow_ma_curr);
   bool buy_rsi_conf  = (rsi_curr > rsi_prev /*&& rsi_curr > smaRsi_curr*/);
   
   // --- SEÑAL DE VENTA (SHORT) ---
   bool sell_cross = (fast_ma_prev >= slow_ma_prev && fast_ma_curr < slow_ma_curr);
   bool sell_rsi_conf = (rsi_curr < rsi_prev /*&& rsi_curr < smaRsi_curr*/);
   
   // --- 2. GESTIÓN DE POSICIONES ABIERTAS (Cierre por Cruce Contratendencia) ---
   CheckAndClosePositions(buy_cross, sell_cross);
   
   // --- 3. APERTURA DE NUEVAS POSICIONES (Solo si no hay posiciones abiertas) ---
   /*
   if (!PositionSelect(_Symbol)) // Verificar si NO hay posiciones abiertas en este símbolo
   {
   */
       if (buy_cross && buy_rsi_conf)
       {
           PrintArray(rsi_array);
           PrintArray(fast_ma_array);
           PrintArray(slow_ma_array);
           Print("BUY fast_ma_prev=", fast_ma_prev,
              " fast_ma_curr=", fast_ma_curr,
              " slow_ma_prev=", slow_ma_prev,
              " slow_ma_curr=", slow_ma_curr,
              " rsi_curr=", rsi_curr,
              " rsi_prev=", rsi_prev /*,
              " smaRsi_curr=", smaRsi_curr*/);
           if (rsi_curr >= RSI_Consolidation_Lower && rsi_curr <= RSI_Consolidation_Upper)
           {
               Print("Filtro de Consolidación Activo: RSI en zona central. No se opera.");
               return; // Salir de la función. No se genera ninguna señal.
           }
           OpenPosition(ORDER_TYPE_BUY);
       }
       else if (sell_cross && sell_rsi_conf)
       {
           PrintArray(rsi_array);
           PrintArray(fast_ma_array);
           PrintArray(slow_ma_array);
           Print("SELL fast_ma_prev=", fast_ma_prev,
              " fast_ma_curr=", fast_ma_curr,
              " slow_ma_prev=", slow_ma_prev,
              " slow_ma_curr=", slow_ma_curr,
              " rsi_curr=", rsi_curr,
              " rsi_prev=", rsi_prev /*,
              " smaRsi_curr=", smaRsi_curr*/);
           if (rsi_curr >= RSI_Consolidation_Lower && rsi_curr <= RSI_Consolidation_Upper)
           {
               Print("Filtro de Consolidación Activo: RSI en zona central. No se opera.");
               return; // Salir de la función. No se genera ninguna señal.
           }
           OpenPosition(ORDER_TYPE_SELL);
       }
   /*
   }   
   */
}

//+------------------------------------------------------------------+
//| Función para Abrir Posición (Buy/Sell)                           |
//| (Optimizada para evitar la estructura MqlSymbolInfo)             |
//+------------------------------------------------------------------+
void OpenPosition(ENUM_ORDER_TYPE type)
{
   MqlTradeRequest request;
   MqlTradeResult  result;
   double          price = 0;
   double          sl = 0;
   double          tp = 0;
   
   // --- OBTENER INFO DEL SÍMBOLO DIRECTAMENTE (SIN MqlSymbolInfo) ---
   
   // Obtener el número de dígitos (necesario para NormalizeDouble)
   int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   
   // Obtener el valor del punto (necesario para calcular SL/TP)
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   
   // --- CÁLCULO DE PRECIOS, SL y TP ---
   if (type == ORDER_TYPE_BUY)
   {
      // Usamos SymbolInfoDouble para obtener el precio actual
      price = SymbolInfoDouble(_Symbol, SYMBOL_ASK); 
      
      // El SL y TP se calculan en base al punto y el valor de Pips
      sl = price - Stop_Loss_Pips * point;
      tp = price + Take_Profit_Pips * point;
   }
   else if (type == ORDER_TYPE_SELL)
   {
      price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      
      sl = price + Stop_Loss_Pips * point;
      tp = price - Take_Profit_Pips * point;
   }
   
   // Llenar la estructura de la solicitud
   ZeroMemory(request);
   request.action   = TRADE_ACTION_DEAL;
   request.symbol   = _Symbol;
   request.volume   = Lot_Size;
   request.type     = type;
   
   request.type_filling = ORDER_FILLING_IOC; // Modo de Llenado Inmediato o Cancelar
   
   request.price    = NormalizeDouble(price, digits);
   request.sl       = NormalizeDouble(sl, digits);
   request.tp       = NormalizeDouble(tp, digits);
   request.deviation= 10; // Desviación máxima permitida
   request.magic    = Magic_Number;
   
   // Enviar la solicitud de trading
   if(!OrderSend(request, result))
   {
      Print("Error al enviar solicitud de orden. Código: ", GetLastError(), ". Price: ", price, ". Point: ", point);
   }
   else
   {
      Print(EnumToString(type), " ejecutada. Ticket: ", result.deal);
   }
}

//+------------------------------------------------------------------+
//| Función de Desinicialización                                     |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Aquí se pueden liberar recursos o hacer limpieza, si es necesario.
   // Por simplicidad, se deja vacío.
}
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Función para verificar y cerrar posiciones por cruce de MA       |
//+------------------------------------------------------------------+
void CheckAndClosePositions(bool buy_signal, bool sell_signal)
{
   MqlTradeRequest request;
   MqlTradeResult  result;
   
   // Recorrer todas las posiciones abiertas
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      // Seleccionar la posición por índice
      if (PositionGetTicket(i))
      {
         // Solo gestionar posiciones del símbolo y Magic Number actual
         if (PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == Magic_Number)
         {
            long position_type = PositionGetInteger(POSITION_TYPE);
            long position_ticket = PositionGetInteger(POSITION_TICKET);
            double volume = PositionGetDouble(POSITION_VOLUME);
            double current_price = (position_type == POSITION_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            
            bool should_close = false;
            
            // Si hay una posición de COMPRA y ocurre un cruce de VENTA
            if (position_type == POSITION_TYPE_BUY && sell_signal)
            {
               should_close = true;
               Print("Cerrando COMPRA por señal de cruce de VENTA (Ticket: ", position_ticket, ")");
            }
            // Si hay una posición de VENTA y ocurre un cruce de COMPRA
            else if (position_type == POSITION_TYPE_SELL && buy_signal)
            {
               should_close = true;
               Print("Cerrando VENTA por señal de cruce de COMPRA (Ticket: ", position_ticket, ")");
            }
            
            if (should_close)
            {
               // Llenar la solicitud de cierre
               ZeroMemory(request);
               request.action = TRADE_ACTION_DEAL;
               request.position = position_ticket;
               request.symbol = _Symbol;
               request.volume = volume;
               request.type = (position_type == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY; // Tipo de cierre opuesto
               request.price = current_price;
               request.deviation = 10;
               request.magic = Magic_Number;
               
               // Enviar la orden de cierre
               OrderSend(request, result);
            }
         }
      }
   }
}

void PrintArray(const double &arr[], string label = "Array")
{
   string result = label + ": [";
   for(int i = 0; i < ArraySize(arr); i++)
   {
      result += DoubleToString(arr[i], 5);
      if(i < ArraySize(arr) - 1)
         result += ", ";
   }
   result += "]";
   Print(result);
}

double GetRSI(int period, int shift)
{
   // Get enough close prices (period + shift + extra for warmup)
   double closes[];
   int barsNeeded = period + shift + period; // extra warmup bars
   
   if(CopyClose(_Symbol, PERIOD_CURRENT, 0, barsNeeded, closes) <= 0)
   {
      Print("Error copiando closes: ", GetLastError());
      return -1;
   }
   
   ArraySetAsSeries(closes, true);
   
   // Calculate initial average gain/loss (Wilder's smoothing)
   double avgGain = 0, avgLoss = 0;
   
   // Start from the oldest bars (high index) toward newer
   int startIdx = barsNeeded - 1;
   
   for(int i = startIdx; i > startIdx - period; i--)
   {
      double change = closes[i-1] - closes[i];
      if(change > 0) avgGain += change;
      else           avgLoss -= change;
   }
   
   avgGain /= period;
   avgLoss /= period;
   
   // Wilder's smoothing forward to the desired shift
   for(int i = startIdx - period; i > shift; i--)
   {
      double change = closes[i-1] - closes[i];
      double gain = (change > 0) ? change : 0;
      double loss = (change < 0) ? -change : 0;
      
      avgGain = (avgGain * (period - 1) + gain) / period;
      avgLoss = (avgLoss * (period - 1) + loss) / period;
   }
   
   if(avgLoss == 0) return 100;
   
   double rs  = avgGain / avgLoss;
   double rsi = 100 - (100 / (1 + rs));
   
   return rsi;
}