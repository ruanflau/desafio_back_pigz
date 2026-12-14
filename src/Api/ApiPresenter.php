<?php

namespace App\Api;

use App\Entity\Task;
use App\Entity\TodoList;
use App\Entity\User;

/** Converte as entidades no JSON devolvido pela API (sem expor senha) */
final class ApiPresenter
{
    /** @return array<string, mixed> */
    public static function user(User $user): array
    {
        return [
            'id' => $user->getId(),
            'email' => $user->getEmail(),
        ];
    }

    /** @return array<string, mixed> */
    public static function list(TodoList $list, User $viewer, bool $withTasks = false): array
    {
        $data = [
            'id' => $list->getId(),
            'title' => $list->getTitle(),
            'owner' => self::user($list->getOwner()),
            'isOwner' => $list->isOwnedBy($viewer),
            'sharedWith' => array_map(self::user(...), $list->getSharedWith()->getValues()),
            'tasksCount' => $list->getTasks()->count(),
            'createdAt' => $list->getCreatedAt()->format(\DATE_ATOM),
        ];

        if ($withTasks) {
            $data['tasks'] = array_map(self::task(...), $list->getTasks()->getValues());
        }

        return $data;
    }

    /** @return array<string, mixed> */
    public static function task(Task $task): array
    {
        return [
            'id' => $task->getId(),
            'title' => $task->getTitle(),
            'done' => $task->isDone(),
            'completedAt' => $task->getCompletedAt()?->format(\DATE_ATOM),
            'createdAt' => $task->getCreatedAt()->format(\DATE_ATOM),
        ];
    }
}
