export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "17.1"
  }
  private: {
    Tables: {
      [_ in never]: never
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      is_room_member: { Args: { p_room_id: string }; Returns: boolean }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
  public: {
    Tables: {
      franchises: {
        Row: {
          asset_path: string | null
          created_at: string
          id: string
          is_active: boolean
          name: string
          short_name: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          asset_path?: string | null
          created_at?: string
          id?: string
          is_active?: boolean
          name: string
          short_name: string
          updated_at?: string
        }
        Update: {
          asset_path?: string | null
          created_at?: string
          id?: string
          is_active?: boolean
          name?: string
          short_name?: string
          updated_at?: string
        }
        Relationships: []
      }
      player_pool_players: {
        Row: {
          base_price_lakh: number
          category: string | null
          created_at: string
          order_hint: number | null
          player_id: string
          pool_id: string
        }
        ComputedFields: never
        Insert: {
          base_price_lakh: number
          category?: string | null
          created_at?: string
          order_hint?: number | null
          player_id: string
          pool_id: string
        }
        Update: {
          base_price_lakh?: number
          category?: string | null
          created_at?: string
          order_hint?: number | null
          player_id?: string
          pool_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "player_pool_players_player_id_fkey"
            columns: ["player_id"]
            isOneToOne: false
            referencedRelation: "players"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "player_pool_players_pool_id_fkey"
            columns: ["pool_id"]
            isOneToOne: false
            referencedRelation: "player_pools"
            referencedColumns: ["id"]
          },
        ]
      }
      player_pools: {
        Row: {
          created_at: string
          format: string
          id: string
          name: string
          reviewed_at: string | null
          season_label: string | null
          source: string | null
          status: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          format: string
          id?: string
          name: string
          reviewed_at?: string | null
          season_label?: string | null
          source?: string | null
          status?: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          format?: string
          id?: string
          name?: string
          reviewed_at?: string | null
          season_label?: string | null
          source?: string | null
          status?: string
          updated_at?: string
        }
        Relationships: []
      }
      players: {
        Row: {
          base_price_lakh: number
          country: string
          created_at: string
          id: string
          image_url: string | null
          is_active: boolean
          name: string
          role: string
          source_url: string | null
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          base_price_lakh: number
          country: string
          created_at?: string
          id?: string
          image_url?: string | null
          is_active?: boolean
          name: string
          role: string
          source_url?: string | null
          updated_at?: string
        }
        Update: {
          base_price_lakh?: number
          country?: string
          created_at?: string
          id?: string
          image_url?: string | null
          is_active?: boolean
          name?: string
          role?: string
          source_url?: string | null
          updated_at?: string
        }
        Relationships: []
      }
      profiles: {
        Row: {
          avatar_url: string | null
          created_at: string
          display_name: string
          id: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          avatar_url?: string | null
          created_at?: string
          display_name: string
          id: string
          updated_at?: string
        }
        Update: {
          avatar_url?: string | null
          created_at?: string
          display_name?: string
          id?: string
          updated_at?: string
        }
        Relationships: []
      }
      room_bans: {
        Row: {
          banned_by: string
          created_at: string
          reason: string | null
          room_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          banned_by: string
          created_at?: string
          reason?: string | null
          room_id: string
          user_id: string
        }
        Update: {
          banned_by?: string
          created_at?: string
          reason?: string | null
          room_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "room_bans_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: false
            referencedRelation: "rooms"
            referencedColumns: ["id"]
          },
        ]
      }
      room_join_attempts: {
        Row: {
          attempted_at: string
          code_fingerprint: string
          id: number
          succeeded: boolean
          user_id: string
        }
        ComputedFields: never
        Insert: {
          attempted_at?: string
          code_fingerprint: string
          id?: never
          succeeded?: boolean
          user_id: string
        }
        Update: {
          attempted_at?: string
          code_fingerprint?: string
          id?: never
          succeeded?: boolean
          user_id?: string
        }
        Relationships: []
      }
      room_members: {
        Row: {
          display_name: string
          is_ready: boolean
          joined_at: string
          member_role: string
          room_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          display_name: string
          is_ready?: boolean
          joined_at?: string
          member_role?: string
          room_id: string
          user_id: string
        }
        Update: {
          display_name?: string
          is_ready?: boolean
          joined_at?: string
          member_role?: string
          room_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "room_members_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: false
            referencedRelation: "rooms"
            referencedColumns: ["id"]
          },
        ]
      }
      room_teams: {
        Row: {
          created_at: string
          franchise_id: string
          id: string
          manager_user_id: string | null
          overseas_count: number
          purse_initial_lakh: number
          purse_remaining_lakh: number
          room_id: string
          spent_lakh: number
          squad_count: number
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          franchise_id: string
          id?: string
          manager_user_id?: string | null
          overseas_count?: number
          purse_initial_lakh: number
          purse_remaining_lakh: number
          room_id: string
          spent_lakh?: number
          squad_count?: number
        }
        Update: {
          created_at?: string
          franchise_id?: string
          id?: string
          manager_user_id?: string | null
          overseas_count?: number
          purse_initial_lakh?: number
          purse_remaining_lakh?: number
          room_id?: string
          spent_lakh?: number
          squad_count?: number
        }
        Relationships: [
          {
            foreignKeyName: "room_teams_franchise_id_fkey"
            columns: ["franchise_id"]
            isOneToOne: false
            referencedRelation: "franchises"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "room_teams_room_id_fkey"
            columns: ["room_id"]
            isOneToOne: false
            referencedRelation: "rooms"
            referencedColumns: ["id"]
          },
        ]
      }
      rooms: {
        Row: {
          created_at: string
          format: string
          host_user_id: string
          id: string
          is_locked: boolean
          name: string
          room_code: string
          settings: NonNullable<Json>
          state_version: number
          status: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          format: string
          host_user_id: string
          id?: string
          is_locked?: boolean
          name: string
          room_code: string
          settings?: NonNullable<Json>
          state_version?: number
          status?: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          format?: string
          host_user_id?: string
          id?: string
          is_locked?: boolean
          name?: string
          room_code?: string
          settings?: NonNullable<Json>
          state_version?: number
          status?: string
          updated_at?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      cancel_room: { Args: { p_room_id: string }; Returns: undefined }
      claim_franchise: {
        Args: { p_franchise_id: string; p_room_id: string }
        Returns: Json
      }
      create_room: {
        Args: { p_format: string; p_name: string; p_settings?: Json }
        Returns: Json
      }
      get_auction_snapshot: { Args: { p_room_code: string }; Returns: Json }
      get_room_snapshot: { Args: { p_room_code: string }; Returns: Json }
      join_room: { Args: { p_display_name: string; p_room_code: string }; Returns: Json }
      leave_room: { Args: { p_room_id: string }; Returns: undefined }
      list_my_rooms: { Args: Record<PropertyKey, never>; Returns: Json }
      place_bid: {
        Args: { p_amount_lakh: number; p_client_request_id: string; p_room_code: string }
        Returns: Json
      }
      release_franchise: { Args: { p_room_id: string }; Returns: undefined }
      remove_room_member: {
        Args: { p_ban?: boolean; p_room_id: string; p_user_id: string }
        Returns: undefined
      }
      set_ready: {
        Args: { p_ready: boolean; p_room_id: string }
        Returns: undefined
      }
      set_room_locked: {
        Args: { p_locked: boolean; p_room_id: string }
        Returns: undefined
      }
      settle_expired_lot: { Args: { p_room_code: string }; Returns: Json }
      set_auction_paused: { Args: { p_paused: boolean; p_room_code: string }; Returns: Json }
      set_auction_timer: { Args: { p_room_code: string; p_seconds: number }; Returns: Json }
      start_auction: { Args: { p_room_id: string }; Returns: Json }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  private: {
    Enums: {},
  },
  public: {
    Enums: {},
  },
} as const
